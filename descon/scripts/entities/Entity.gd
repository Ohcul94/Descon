extends CharacterBody2D
class_name Entity

# precargas estáticas de optimización de rendimiento (v313.0)
const SpheresManagerScript = preload("res://scripts/systems/SpheresManager.gd")
const EntityHUDScript = preload("res://scripts/entities/EntityHUD.gd")
const DamageTextScript = preload("res://scripts/ui/DamageText.gd")
const EnergyShieldShader = preload("res://VFX/shaders/custom/energy_shield.gdshader")
const HitFlashShader = preload("res://VFX/shaders/custom/hit_flash.gdshader")
const ColorAuraShader = preload("res://VFX/shaders/custom/color_aura.gdshader")
const ColorBeamShader = preload("res://VFX/shaders/custom/color_beam.gdshader")
const SpaceExplosionScript = preload("res://VFX/scripts/procedural/SpaceExplosion.gd")
const WreckageDrawingScript = preload("res://scripts/ui/WreckageDrawing.gd")
const WreckageLabelTrackerScript = preload("res://scripts/ui/WreckageLabelTracker.gd")
const EntityMechanicsVFXScript = preload("res://VFX/scripts/visuals/EntityMechanicsVFX.gd")
var _mechanics_vfx: EntityMechanicsVFX = null
const DashSparkTexture = preload("res://VFX/textures/T_VFX_sparks112.jpg")
const VFX_HexTexture = preload("res://VFX/textures/T_Hex1_inv.jpg")
const VFX_SmokeTexture = preload("res://VFX/textures/T_VFX_Smoke_4_alpha.PNG")
const VFX_FlareTexture = preload("res://VFX/textures/T_VFX_Flare_15.PNG")
const VFX_GlowTexture = preload("res://VFX/textures/T_VFX_Glo31.png")
const VFX_FireBallTexture = preload("res://VFX/textures/T_VFX_FireBall_s1_alpha.jpg")
const VFX_SmokePuffTexture = preload("res://VFX/textures/T_VFX_smoke_1.PNG")
const VoidAuraShader = preload("res://VFX/shaders/custom/void_aura.gdshader")
const VFX_WaterNormalTexture = preload("res://VFX/textures/T_GW_WaterNormal_01_b.PNG")
# Propulsión 3D: precargados para no construir resources en runtime (FPS)
const PropProcMaterial = preload("res://VFX/materials/propulsion/propulsion_material.tres")
const PropMeshMaterial = preload("res://VFX/materials/propulsion/propulsion_mesh_material.tres")
const PropSparkProcMaterial = preload("res://VFX/materials/propulsion/propulsion_spark_material.tres")

static var _combat_icon_cache: Dictionary = {}
const _COMBAT_AMMO_ICON_FALLBACKS: Dictionary = {
	"laser": "res://assets/Municiones/Iconos/laser/Laser.png",
	"missile": "res://assets/Municiones/Iconos/missile/Missile.png",
	"mine": "res://assets/Municiones/Iconos/mine/Mine.png",
	"siphon": "res://assets/Municiones/Iconos/siphon/Siphon.png",
	"emp": "res://assets/Municiones/Iconos/emp/Emp.png",
	"electron": "res://assets/Municiones/Iconos/electron/Electron.png",
	"melee": "res://assets/Municiones/Iconos/melee/Melee.png",
	"heal": "res://assets/Municiones/Iconos/heal/Heal.png",
}
const _COMBAT_SKILL_ICON_FALLBACKS: Dictionary = {
	"blink": "res://assets/Skills/Iconos/Utilidad/Destello/Destello.png",
	"teleport": "res://assets/Skills/Iconos/Utilidad/Destello/Destello.png",
	"turbo impulso": "res://assets/Skills/Iconos/Utilidad/Turbo Impulso/Turbo Impulso.png",
	"hyper dash": "res://assets/Skills/Iconos/Utilidad/HyperDash/HyperDash.png",
	"dash": "res://assets/Skills/Iconos/Utilidad/HyperDash/HyperDash.png",
	"invulnerabilidad": "res://assets/Skills/Iconos/Utilidad/Invulnerabilidad/Invulnerabilidad.png",
	"invul": "res://assets/Skills/Iconos/Utilidad/Invulnerabilidad/Invulnerabilidad.png",
	"stealth": "res://assets/Skills/Iconos/Utilidad/Invisibilidad/Invisibilidad.png",
	"resurreccion": "res://assets/Skills/Iconos/Utilidad/Resurrecion/Resurrecion.png",
	"reflect omega": "res://assets/Skills/Iconos/Ataque/Reflect/Reflect.png",
	"reflect shield": "res://assets/Skills/Iconos/Ataque/Reflect/Reflect.png",
	"esfera de terror": "res://assets/Skills/Iconos/Ataque/Miedo/Miedo.png",
	"provocacion": "res://assets/Skills/Iconos/Ataque/Provocacion/Provocacion.png",
	"hookshot": "res://assets/Skills/Iconos/Ataque/Hookshot/Hookshot.png",
	"vinculo vital": "res://assets/Skills/Iconos/Cura/Vinculo Vital/Vinculo Vital.png",
	"vital link": "res://assets/Skills/Iconos/Cura/Vinculo Vital/Vinculo Vital.png",
	"regeneracion alfa": "res://assets/Skills/Iconos/Cura/Regeneracion Alfa/Regeneracion Alfa.png",
	"alpha regen": "res://assets/Skills/Iconos/Cura/Regeneracion Alfa/Regeneracion Alfa.png",
	"baliza de curacion": "res://assets/Skills/Iconos/Cura/Baliza Curativa/Baliza Curativa.png",
	"auto reparacion": "res://assets/Skills/Iconos/Cura/Auto Reparacion/AutoReparacion.png",
	"nano regeneracion": "res://assets/Skills/Iconos/Cura/Nano Regeneracion/Nano Regeneracion.png",
	"heal": "res://assets/Skills/Iconos/Cura/Auto Reparacion/AutoReparacion.png",
	"escudo celular": "res://assets/Skills/Iconos/Defensa/Escudo Celular/Escudo Celular.png",
	"shield": "res://assets/Skills/Iconos/Defensa/Escudo Celular/Escudo Celular.png",
	"smoke bomb": "res://assets/Skills/Iconos/Defensa/Bomba de Humo/Bomba de Humo.png",
	"frost trail": "res://assets/Skills/Iconos/Defensa/Camino de Hielo/Camino de Hielo.png",
	"barrera de viento": "res://assets/Skills/Iconos/Defensa/Barrera de Viento/Barrera de Viento.png",
	"ult sobrecarga": "res://assets/Skills/Iconos/Definitivas/Sobrecarga Omega/Sobrecarga Omega.png",
	"sobrecarga omega": "res://assets/Skills/Iconos/Definitivas/Sobrecarga Omega/Sobrecarga Omega.png",
	"ult ejecucion": "res://assets/Skills/Iconos/Definitivas/Sentencia de Ejecucion/Sentencia de Ejecucion.png",
	"sentencia de ejecucion": "res://assets/Skills/Iconos/Definitivas/Sentencia de Ejecucion/Sentencia de Ejecucion.png",
	"ult bastion": "res://assets/Skills/Iconos/Definitivas/Bastion Colosal/Bastion Colosal.png",
	"bastion colosal": "res://assets/Skills/Iconos/Definitivas/Bastion Colosal/Bastion Colosal.png",
	"ult vortice": "res://assets/Skills/Iconos/Definitivas/Pulso Disruptor/Pulso Disruptor.png",
	"pulso disruptor": "res://assets/Skills/Iconos/Definitivas/Pulso Disruptor/Pulso Disruptor.png",
	"ult florecer": "res://assets/Skills/Iconos/Definitivas/Florecer Vital/Florecer Vital.png",
	"florecer vital": "res://assets/Skills/Iconos/Definitivas/Florecer Vital/Florecer Vital.png",
	"ult santuario": "res://assets/Skills/Iconos/Definitivas/Santuario Purificador/Santuario Purificador.png",
	"santuario purificador": "res://assets/Skills/Iconos/Definitivas/Santuario Purificador/Santuario Purificador.png",
	"ult fantasma": "res://assets/Skills/Iconos/Definitivas/Paso Fantasma/Paso Fantasma.png",
	"paso fantasma": "res://assets/Skills/Iconos/Definitivas/Paso Fantasma/Paso Fantasma.png",
	"ult overclock": "res://assets/Skills/Iconos/Definitivas/Overclock Temporal/Overclock Temporal.png",
	"overclock temporal": "res://assets/Skills/Iconos/Definitivas/Overclock Temporal/Overclock Temporal.png",
}

static func _norm_action_key(raw: String) -> String:
	var s = raw.strip_edges().to_lower()
	s = s.replace("á", "a").replace("é", "e").replace("í", "i").replace("ó", "o").replace("ú", "u")
	s = s.replace("-", " ").replace("_", " ")
	return s

static func get_action_icon_texture(action_key: String, prefer_ammo: bool = false) -> Texture2D:
	var norm = _norm_action_key(action_key)
	if norm == "":
		return null
	var cache_key = ("ammo:" if prefer_ammo else "skill:") + norm
	if _combat_icon_cache.has(cache_key):
		return _combat_icon_cache[cache_key]

	var icon_path = ""
	var ml = Engine.get_main_loop()
	var nm = ml.root.get_node_or_null("NetworkManager") if (ml is SceneTree) else null
	if nm and typeof(nm.get("server_config")) == TYPE_DICTIONARY:
		var sc: Dictionary = nm.get("server_config")
		if prefer_ammo:
			var shop_ammo = sc.get("shopItems", {}).get("ammo", {})
			if typeof(shop_ammo) == TYPE_DICTIONARY and shop_ammo.has(norm):
				var arr = shop_ammo[norm]
				if typeof(arr) == TYPE_ARRAY and not arr.is_empty() and typeof(arr[0]) == TYPE_DICTIONARY:
					icon_path = str(arr[0].get("icon", ""))
		if icon_path == "":
			var skills_cfg = sc.get("skillsData", {})
			if typeof(skills_cfg) == TYPE_DICTIONARY:
				for sk_k in skills_cfg:
					if _norm_action_key(str(sk_k)) == norm and typeof(skills_cfg[sk_k]) == TYPE_DICTIONARY:
						icon_path = str(skills_cfg[sk_k].get("icon", ""))
						break
		if icon_path == "" and not prefer_ammo:
			var shop_ammo2 = sc.get("shopItems", {}).get("ammo", {})
			if typeof(shop_ammo2) == TYPE_DICTIONARY and shop_ammo2.has(norm):
				var arr2 = shop_ammo2[norm]
				if typeof(arr2) == TYPE_ARRAY and not arr2.is_empty() and typeof(arr2[0]) == TYPE_DICTIONARY:
					icon_path = str(arr2[0].get("icon", ""))

	if icon_path == "" or not ResourceLoader.exists(icon_path):
		if prefer_ammo:
			icon_path = str(_COMBAT_AMMO_ICON_FALLBACKS.get(norm, _COMBAT_SKILL_ICON_FALLBACKS.get(norm, "")))
		else:
			icon_path = str(_COMBAT_SKILL_ICON_FALLBACKS.get(norm, _COMBAT_AMMO_ICON_FALLBACKS.get(norm, "")))

	var tex: Texture2D = null
	if icon_path != "" and ResourceLoader.exists(icon_path):
		tex = load(icon_path)
	_combat_icon_cache[cache_key] = tex
	return tex

signal debuffs_updated

const DEBUFF_MAP = {
	"stunned": {"type": "stun", "icon": "🛡️", "color": Color(0.5, 0.5, 0.5), "name": "Stun"},
	"bleeding": {"type": "bleed", "icon": "🩸", "color": Color(0.9, 0.1, 0.1), "name": "Bleed"},
	"poisoned": {"type": "poison", "icon": "🧪", "color": Color(0.7, 0.1, 0.9), "name": "Poison"},
	"slowed": {"type": "slow", "icon": "❄️", "color": Color(0.0, 0.7, 1.0), "name": "Slow"},
	"feared": {"type": "fear", "icon": "💫", "color": Color(0.8, 0.2, 0.8), "name": "Fear"},
	"frozen": {"type": "freeze", "icon": "🧊", "color": Color(0.3, 0.6, 1.0), "name": "Freeze"},
	"provoked": {"type": "provoked", "icon": "🎯", "color": Color(1.0, 0.4, 0.0), "name": "Provocación"},
	"polymorphed": {"type": "poly", "icon": "🟦", "color": Color(0.2, 0.8, 1.0), "name": "Polimorfia"},
	"rooted": {"type": "root", "icon": "🌱", "color": Color(0.35, 0.75, 0.25), "name": "Enraizado"},
	"silenced": {"type": "silence", "icon": "🔇", "color": Color(0.6, 0.6, 0.65), "name": "Silencio"},
	"vulnerable": {"type": "vulnerable", "icon": "💔", "color": Color(0.35, 0.88, 1.0), "name": "Vulnerable"},
}

const BUFF_MAP = {
	"heal": {"icon": "💚", "color": Color(0.0, 0.8, 0.2), "name": "Heal"},
	"electron_speed": {"icon": "⚡", "color": Color(1.0, 0.8, 0.0), "name": "Speed"},
	"ult_dmg": {"icon": "🔥", "color": Color(1.0, 0.35, 0.15), "name": "Sobrecarga"},
	"ult_dr": {"icon": "🔰", "color": Color(0.25, 0.65, 1.0), "name": "Mitigación"},
	"ult_cast": {"icon": "⏱️", "color": Color(0.2, 0.95, 0.95), "name": "Overclock"},
	"ult_speed": {"icon": "💨", "color": Color(0.72, 0.45, 1.0), "name": "Impulso"},
	"ambush": {"icon": "🗡️", "color": Color(0.78, 0.48, 1.0), "name": "Emboscada"},
	"reflect": {"icon": "🪞", "color": Color(1.0, 0.25, 0.35), "name": "Reflejo"},
	"invul": {"icon": "✨", "color": Color(1.0, 0.85, 0.2), "name": "Invulnerable"},
	"stealth": {"icon": "👻", "color": Color(0.55, 0.65, 0.85), "name": "Sigilo"},
	"turbo": {"icon": "🚀", "color": Color(1.0, 0.78, 0.2), "name": "Turbo"},
	"hyper_dash": {"icon": "💨", "color": Color(0.35, 0.9, 1.0), "name": "Hiper-Impulso"},
}

# Nuevos VFX de escudos
const VFXShieldHexScene = preload("res://VFX/scenes/shields/VFX_Shield_hex.tscn")
const VFXShieldDemonScene = preload("res://VFX/scenes/shields/VFX_Shield_demon.tscn")
const VFXShieldGreenScene = preload("res://VFX/scenes/shields/VFX_Shield_green.tscn")
const VFXShieldYellowScene = preload("res://VFX/scenes/shields/VFX_Shield_yellow.tscn")
var _vfx_heal_pulse_scene: PackedScene = null
var _vfx_heal_leaves_scene: PackedScene = null
var _vfx_shield_burst_scene: PackedScene = null
var _vfx_shield_cellular_scene: PackedScene = null
var _vfx_turbo_impulse_scene: PackedScene = null
var _vfx_hyper_dash_scene: PackedScene = null
var _last_shield_cell_ms: int = 0

const VFXHitHexScene = preload("res://VFX/scenes/hits/VFX_Hit_Hex_Sphere.tscn")
const VFXHitDemonScene = preload("res://VFX/scenes/hits/VFX_Hit_sphere_demon.tscn")
const VFXHitGreenScene = preload("res://VFX/scenes/hits/VFX_Hit_sphere_green.tscn")
const VFXHitYellowScene = preload("res://VFX/scenes/hits/VFX_Hit_sphere_bbasic.tscn")

# Proyectil e impactos 3D de Reflect (devuelve ataque con shaders de VFX)
const VFXLaserProjectileScene = preload("res://VFX/scenes/projectiles/VFX_Laser_projectile.tscn")
const VFXLaserHitScene = preload("res://VFX/scenes/hits/VFX_Laser_Hit.tscn")

# Caché de modelos 3D centralizada en VFXSystem (v313.7)

# Pre-cargado estático de texturas de habilidades de enemigos para evitar lag (v313.3)
const TEX_REFLECT_AURA = preload("res://VFX/textures/skills/Reflect (Rojo)/Reflect Aura (Transp).png")
const TEX_REFLECT_IMPACT = preload("res://VFX/textures/skills/Reflect (Rojo)/Reflect (Transp).png")


# Caché estática de recursos para propulsión 3D optimizada
static var _prop_proc_material: ParticleProcessMaterial = null
static var _prop_material: StandardMaterial3D = null
# Rampas de color por tier de velocidad (0 celeste → 4 dorada especial)
static var _prop_tier_ramps: Array = []

# --- Flyweight Static Cache para Habilidades y Efectos de Combate (Zero Allocation / Zero Shader Hitch) ---
static var _turbo_mesh: QuadMesh = null
static var _turbo_mat: StandardMaterial3D = null
static var _turbo_pm: ParticleProcessMaterial = null

static var _hyper_mesh: QuadMesh = null
static var _hyper_mat: StandardMaterial3D = null
static var _hyper_pm: ParticleProcessMaterial = null

static var _taunt_mesh: QuadMesh = null
static var _taunt_mat: StandardMaterial3D = null
static var _taunt_grad: Gradient = null

static var _frost_mesh: QuadMesh = null
static var _frost_mat: StandardMaterial3D = null
static var _frost_grad: Gradient = null
static var _frost_line_mat: CanvasItemMaterial = null

static var _blink_core_mesh: SphereMesh = null
static var _blink_core_mat: StandardMaterial3D = null
static var _blink_spark_mesh: SphereMesh = null
static var _blink_spark_mat: StandardMaterial3D = null

static var _sd_core_mesh: SphereMesh = null
static var _sd_core_mat: ShaderMaterial = null
static var _sd_ring_mesh: TorusMesh = null
static var _sd_ring_mat: StandardMaterial3D = null

static var _reflect_spark_mesh: SphereMesh = null
static var _reflect_spark_mat: StandardMaterial3D = null

static func _ensure_entity_vfx_static_cache() -> void:
	if _turbo_mesh != null:
		return

	# 1. Turbo Impulso
	_turbo_mesh = QuadMesh.new()
	_turbo_mesh.size = Vector2(0.12, 0.12)
	_turbo_mat = StandardMaterial3D.new()
	_turbo_mat.albedo_color = Color(1.0, 0.85, 0.4)
	_turbo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_turbo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_turbo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_turbo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_turbo_mat.albedo_texture = DashSparkTexture
	_turbo_mesh.material = _turbo_mat

	_turbo_pm = ParticleProcessMaterial.new()
	_turbo_pm.direction = Vector3(-1, 0, 0)
	_turbo_pm.spread = 22.0
	_turbo_pm.gravity = Vector3(0, -0.3, 0)
	_turbo_pm.initial_velocity_min = 2.5
	_turbo_pm.initial_velocity_max = 5.5
	_turbo_pm.scale_min = 1.0
	_turbo_pm.scale_max = 2.0
	var grad_turbo = Gradient.new()
	grad_turbo.set_color(0, Color(1.0, 0.9, 0.5, 1.0))
	grad_turbo.add_point(0.4, Color(1.0, 0.7, 0.2, 0.7))
	grad_turbo.set_color(grad_turbo.get_point_count() - 1, Color(0.5, 0.15, 0.0, 0.0))
	var grad_turbo_tex = GradientTexture1D.new()
	grad_turbo_tex.gradient = grad_turbo
	_turbo_pm.color_ramp = grad_turbo_tex

	# 2. Hyper Dash
	_hyper_mat = StandardMaterial3D.new()
	_hyper_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hyper_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_hyper_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hyper_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hyper_mat.albedo_texture = DashSparkTexture

	_hyper_mesh = QuadMesh.new()
	_hyper_mesh.size = Vector2(0.4, 0.4)
	_hyper_mesh.material = _hyper_mat

	_hyper_pm = ParticleProcessMaterial.new()
	_hyper_pm.gravity = Vector3.ZERO
	_hyper_pm.direction = Vector3(-1, 0, 0)
	_hyper_pm.spread = 25.0
	_hyper_pm.initial_velocity_min = 4.0
	_hyper_pm.initial_velocity_max = 8.0
	var grad_hyper = Gradient.new()
	grad_hyper.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	grad_hyper.add_point(0.4, Color(1.0, 0.7, 0.2, 0.8))
	grad_hyper.set_color(grad_hyper.get_point_count() - 1, Color(0.6, 0.2, 0.05, 0.0))
	var grad_hyper_tex = GradientTexture1D.new()
	grad_hyper_tex.gradient = grad_hyper
	_hyper_pm.color_ramp = grad_hyper_tex

	# 3. Taunt
	_taunt_mat = StandardMaterial3D.new()
	_taunt_mat.albedo_color = Color(1.0, 0.35, 0.15, 1.0)
	_taunt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_taunt_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_taunt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_taunt_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED

	_taunt_mesh = QuadMesh.new()
	_taunt_mesh.size = Vector2(0.8, 0.8)
	_taunt_mesh.material = _taunt_mat

	_taunt_grad = Gradient.new()
	_taunt_grad.set_color(0, Color(1.0, 0.5, 0.2, 0.8))
	_taunt_grad.add_point(0.5, Color(1.0, 0.2, 0.1, 0.4))
	_taunt_grad.set_color(_taunt_grad.get_point_count() - 1, Color(0.5, 0.0, 0.0, 0.0))

	# 4. Frost Trail / Activar
	_frost_mat = StandardMaterial3D.new()
	_frost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_frost_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_frost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_frost_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_frost_mat.vertex_color_use_as_albedo = true
	_frost_mat.albedo_texture = DashSparkTexture

	_frost_mesh = QuadMesh.new()
	_frost_mesh.size = Vector2(0.22, 0.22)
	_frost_mesh.material = _frost_mat

	_frost_grad = Gradient.new()
	_frost_grad.set_color(0, Color(0.95, 0.99, 1.0, 1.0))
	_frost_grad.add_point(0.4, Color(0.5, 0.82, 1.0, 0.85))
	_frost_grad.set_color(_frost_grad.get_point_count() - 1, Color(0.2, 0.5, 1.0, 0.0))

	_frost_line_mat = CanvasItemMaterial.new()
	_frost_line_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	# 5. Blink
	_blink_core_mesh = SphereMesh.new()
	_blink_core_mesh.radius = 0.16
	_blink_core_mesh.height = 0.32
	_blink_core_mesh.radial_segments = 10
	_blink_core_mesh.rings = 5

	_blink_core_mat = StandardMaterial3D.new()
	_blink_core_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	_blink_core_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
	_blink_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blink_core_mat.albedo_color = Color(3.2, 2.5, 1.4, 0.95)

	_blink_spark_mesh = SphereMesh.new()
	_blink_spark_mesh.radius = 0.038
	_blink_spark_mesh.height = 0.076
	_blink_spark_mesh.radial_segments = 6
	_blink_spark_mesh.rings = 3

	_blink_spark_mat = StandardMaterial3D.new()
	_blink_spark_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	_blink_spark_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD

	# 6. Strange Dimension Portal
	_sd_core_mesh = SphereMesh.new()
	_sd_core_mesh.radius = 1.5
	_sd_core_mesh.radial_segments = 32
	_sd_core_mesh.rings = 32

	_sd_core_mat = ShaderMaterial.new()
	_sd_core_mat.shader = VoidAuraShader
	_sd_core_mat.set_shader_parameter("core_color", Color(0.6, 0.1, 0.9))
	_sd_core_mat.set_shader_parameter("mid_color", Color(0.4, 0.0, 0.6))
	_sd_core_mat.set_shader_parameter("rim_color", Color(0.8, 0.2, 1.0))
	_sd_core_mat.set_shader_parameter("intensity", 2.0)

	_sd_ring_mesh = TorusMesh.new()
	_sd_ring_mesh.inner_radius = 1.8
	_sd_ring_mesh.outer_radius = 2.0

	_sd_ring_mat = StandardMaterial3D.new()
	_sd_ring_mat.albedo_color = Color(0.6, 0.1, 0.9, 0.7)
	_sd_ring_mat.emission_enabled = true
	_sd_ring_mat.emission = Color(0.6, 0.1, 0.9)
	_sd_ring_mat.emission_energy_multiplier = 3.0
	_sd_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sd_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# 7. Reflect Sparks
	_reflect_spark_mesh = SphereMesh.new()
	_reflect_spark_mesh.radius = 0.03
	_reflect_spark_mesh.height = 0.06

	_reflect_spark_mat = StandardMaterial3D.new()
	_reflect_spark_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	_reflect_spark_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
	_reflect_spark_mat.albedo_color = Color(3.5, 0.6, 0.15, 1.0)
	_reflect_spark_mesh.material = _reflect_spark_mat

# Velocidad (px/s) hasta la que la propulsión va de 0 → intensidad plena.
# Por encima queda uniforme. Al frenar se recorre la misma rampa al revés.
const PROPULSION_RAMP_SPEED := 60.0

# Entity.gd (v150.21 - Non-Triangular Xeno Engine & Raw Variant Support)
# Eliminación Absoluta de Triángulos en Enemigos. Siluetas Geométricas Puras.

var entity_id: String = ""
var _3d_propulsion: GPUParticles3D = null
var _vfx_ship_propulsion_scene: PackedScene = null
var _3d_propulsion_jets: Array = [] # Instancias de VFX_Ship_Propulsion por cada ancla Thruster
var _prop_ignition: float = 0.0 # 0→1: encendido suave de la llama (alfa, sin recortar partículas)
var _prop_mesh_mat: StandardMaterial3D = null # Material propio por entidad (alpha animable)
var _prop_proc_mat: ParticleProcessMaterial = null # Process material propio (color_ramp por velocidad)
var _prop_color_tier: int = -1 # Tier de color actual (-1 = sin aplicar aún)
var _prop_sparks: GPUParticles3D = null # Chispas premium solo en tier dorado (451+)
var _prop_spark_mat: StandardMaterial3D = null # Alfa de las chispas
var _3d_propulsion_extra: Array = [] # Emisores extra si el GLB trae varios Thruster
var _prop_sparks_extra: Array = [] # Chispas extra a juego con cada Thruster
var db_id: String = "" # v243.80: Identidad persistente (MongoDB ID)
var username: String = "Unknown"
var entity_type: int = 1
var raw_entity_type: String = "1" # Mantiene el sufijo de variante, e.g. "6-C"
var clan_tag: String = "" # v244.110: Siglas de Flota

var max_hp: float = 0.0; var is_rage: bool = false # v238.70: Modo Furia (ex-Ryze)

var current_hp: float = 0.0
var max_shield: float = 0.0; var current_shield: float = 0.0
var _display_hp: float = 0.0 # v190.85: Interpolación visual de vida
var _display_shield: float = 0.0 # v190.85: Interpolación visual de escudo
var _has_synced_stats: bool = false
var status_effects: Dictionary = {} # v268.68: Almacén de estados (Stun, Frozen, etc.)
var hp_regen: float = 5.0; var sh_regen: float = 15.0
var current_ship_id: int = 1
@export var speed: float = 300.0
var _temp_speed_bonus: float = 0.0
var _dash_speed_bonus: float = 0.0
var _dash_timer: float = 0.0
var _turbo_active: bool = false
var _turbo_elapsed: float = 0.0
var _turbo_cfg: Dictionary = {}
var _turbo_speed_bonus: float = 0.0
var _turbo_vfx_node: Node3D = null
var _hyper_vfx_node: Node3D = null
var taunt_target_id: String = ""
var _taunt_local_timer: float = 0.0
var _taunt_link_vfx: Node3D = null
var _last_prop_pos: Vector2 = Vector2.ZERO
var _last_debuff_popup_time: int = 0
var target_position: Vector2 = Vector2.ZERO
var target_rotation: float = 0.0

var is_dead: bool = false
var is_god: bool = false
var in_strange_dimension: bool = false
var is_in_strange_dimension: bool = false
var last_combat_time: float = 0

var _last_rendered_hp: float = -1.0
var _last_rendered_shield: float = -1.0
var _last_rendered_max_hp: float = -1.0
var _last_rendered_max_shield: float = -1.0
var _last_rendered_username: String = ""
var _last_rendered_clan_tag: String = ""
var _last_rendered_is_rage: bool = false
var _last_rendered_pvp_status: bool = false
var _last_rendered_party_role: String = ""
var _execution_marker_active: bool = false
var _execution_marker_last: bool = false

@onready var name_tag = get_node_or_null("NameTag")
var _ui_wrapper: Node2D = null
var _combat_text_layer: Node2D = null
var sprite: Sprite2D = null
var anim_player: AnimationPlayer = null

# v219.95: SISTEMA DE FÍSICAS 3D DINÁMICAS
var _3d_model: Node3D = null
var _3d_anim_player: AnimationPlayer = null
var _last_position_for_anim: Vector2 = Vector2.ZERO
var _idle_anims_list: Array = []
var _current_idle_idx: int = 0
var _last_target_anim: String = ""
var world_root_3d: Node3D = null
var accessory_pivot_3d: Node3D = null
var _3d_spheres: Array = [null, null, null, null]
var _spheres_angle: float = 0.0
var _last_rot2d: float = 0.0
var _bank_target: float = 0.0
var _bank_current: float = 0.0
var _ship_rot_mem: Dictionary = {}
var pvp_status: bool = false
var reflect_timer: float = 0.0
var _last_reflect_vfx_ms: int = 0 # Anti-spam del VFX de impacto de reflect
var shield_visual_timer: float = 0.0
var heal_visual_timer: float = 0.0
var ult_heal_buff_timer: float = 0.0
var _ult_heal_buff_particles: GPUParticles3D = null
var ult_phantom_timer: float = 0.0
var _ult_phantom_vfx: Node3D = null
var _vfx_ult_phantom_scene: PackedScene = null
var ult_overclock_timer: float = 0.0
var _ult_overclock_vfx: Node3D = null
var _vfx_ult_overclock_scene: PackedScene = null
var invulnerable_timer: float = 0.0
var is_invulnerable: bool = false # v2.7: Sincronía autoritativa
var vulnerability_timer: float = 0.0 # v903.3: Ventana de vulnerabilidad (El Juicio del Coloso)
var vulnerability_mult: float = 1.0
var _last_local_hit_ms: int = 0
var _vuln_ring_3d: MeshInstance3D = null
var is_hovered: bool = false # v302.1: Feedback de apuntado
var is_selected: bool = false # Indicador de target activo
var _reflect_aura: Sprite2D = null
var _active_shield_vfx: Node3D = null
var _dying_shield_vfx: Node3D = null
var _heal_shield_scale: float = 1.0
var _active_shield_type: String = ""

var _collision_shape: CollisionShape2D = null
var _hit_flash_material: ShaderMaterial = null
var _hit_flash_material_3d: StandardMaterial3D = null
# v302.5: Feedback de apuntado
var _hover_outline_material: StandardMaterial3D = null # v302.5: Outline estilo LoL
var _selection_outline_material: StandardMaterial3D = null # Outline dorado para target
var _stealth_material: StandardMaterial3D = null
var _strange_dimension_material: StandardMaterial3D = null
var _debuff_overlay_material: StandardMaterial3D = null
var _current_applied_overlay: Material = null
var _current_applied_next_pass: Material = null
var poison_timer: float = 0.0
var bleed_timer: float = 0.0
var slow_timer: float = 0.0
# v410.3: Flag autoritativo de polimorfia — solo se setea desde playerStatSync (isPolymorphed/polymorphed explícito)
# Los ticks de movimiento (playerMoved) NO pueden cambiar este valor
var _poly_authoritative: bool = false
var _vfx_container_2d: Node2D = null
var _is_currently_invisible: bool = false
var is_burrowed: bool = false
var server_in_combat: bool = false
var _burrow_y_offset: float = 0.0
var _burrow_emerging: bool = false
var _burrow_diving: bool = false
var _burrow_lock_free_rotation: bool = false
var _ascension_y_offset: float = 0.0 # v414: Offset vertical de Ascensión (vuela hacia el cielo)

var debuffs: Dictionary = {} # { type: {"time_left": float, "total": float, "stacks": int} }
var _is_currently_camouflaged: bool = false
var _is_ally: bool = false
var _cached_viewport: SubViewport = null # Cache para frustum culling

# Cache para optimización de rendimiento
var _cached_map: Node = null
var _cached_camera_3d: Camera3D = null
var _cached_sub_viewport: SubViewport = null
var _cached_camera_2d: Camera2D = null
var _cached_player: Node = null
var _cached_spheres_manager: Node = null

# --- SISTEMA DE PUNTERÍA PROYECTADA (v2.5D) ---
# Traduce la posición del mouse en pantalla a coordenadas 3D reales del mundo cuando la cámara está en perspectiva.
func get_aim_target_3d(mouse_pos_2d: Vector2) -> Vector3:
	var map_node = _get_map_node()
	if not is_instance_valid(map_node) or not is_instance_valid(_cached_camera_3d) or map_node.use_orthogonal:
		# Modo 2D / Ortogonal: Retornar posición plana extendida al 3D (Z=0)
		return Vector3(mouse_pos_2d.x * (map_node.scale_factor if map_node else 1.0), 0.0, mouse_pos_2d.y * (map_node.scale_factor if map_node else 1.0) * 1.4142)

	# Modo Perspectiva: Realizar Raycast desde la cámara 3D
	var cam = _cached_camera_3d
	var sub_vp = _cached_sub_viewport
	var container = map_node.viewport_container if map_node else null
	
	# Obtener tamaño real de renderizado del SubViewport (con stretch, el container override el tamaño)
	var sub_size = Vector2.ZERO
	if is_instance_valid(sub_vp) and sub_vp.size.x > 0:
		sub_size = Vector2(sub_vp.size)
	elif is_instance_valid(container) and container.size.x > 0:
		sub_size = Vector2(container.size)
	
	var main_size = Vector2(get_viewport().get_visible_rect().size)
	
	# Escalar mouse del viewport principal al espacio del SubViewport
	var adjusted_mouse = mouse_pos_2d
	if sub_size.x > 0 and main_size.x > 0 and sub_size != main_size:
		adjusted_mouse = mouse_pos_2d * (sub_size / main_size)
	
	var ray_length = 2000.0
	var from = cam.project_ray_origin(adjusted_mouse)
	var to = from + cam.project_ray_normal(adjusted_mouse) * ray_length
	
	# Intersección plana con el plano Y=0 (suelo del juego)
	var plane = Plane(Vector3.UP, 0.0)
	var intersect = plane.intersects_ray(from, to)
	
	return intersect if intersect != null else Vector3.ZERO

func invalidate_map_cache():
	_cached_map = null
	_cached_camera_3d = null
	_cached_sub_viewport = null
	_cached_camera_2d = null

func _get_map_node() -> Node:
	if not is_instance_valid(_cached_map) or not is_instance_valid(_cached_camera_3d) or not is_instance_valid(_cached_sub_viewport):
		_cached_map = get_tree().get_first_node_in_group("map")
		if is_instance_valid(_cached_map):
			_cached_camera_3d = _cached_map.get("camera_3d")
			_cached_sub_viewport = _cached_map.get("sub_viewport")
		else:
			_cached_camera_3d = null
			_cached_sub_viewport = null
	return _cached_map

func _get_camera_2d() -> Camera2D:
	if not is_instance_valid(_cached_camera_2d):
		_cached_camera_2d = get_viewport().get_camera_2d()
	return _cached_camera_2d

func _get_player_node() -> Node:
	if not is_instance_valid(_cached_player):
		_cached_player = get_tree().get_first_node_in_group("player")
	return _cached_player

func _get_spheres_manager() -> Node:
	if not is_instance_valid(_cached_spheres_manager):
		_cached_spheres_manager = get_node_or_null("SpheresManager")
	return _cached_spheres_manager

func _ready():
	add_to_group("entities")
	_vfx_container_2d = Node2D.new()
	_vfx_container_2d.name = "VFXContainer2D"
	add_child(_vfx_container_2d)
	motion_mode = MOTION_MODE_FLOATING 
	safe_margin = 0.5 # v235.99: Margen de seguridad aumentado para evitar 'pegamento'


	
	# v235.56: Inicialización Universal de Esferas
	var sm_script = SpheresManagerScript
	if sm_script:
		var sm = sm_script.new()
		sm.name = "SpheresManager"
		add_child(sm)
		sm.spheres_updated.connect(_update_3d_spheres)

	# Inicialización de VFX de Mecánicas Desacoplado
	var mvfx_script = EntityMechanicsVFXScript
	if mvfx_script:
		_mechanics_vfx = mvfx_script.new()
		_mechanics_vfx.name = "EntityMechanicsVFX"
		_mechanics_vfx.setup(self)
		add_child(_mechanics_vfx)

	z_index = 1 # v166.60: Por encima de las estrellas
	if is_in_group("enemies") or get_meta("is_pooled", false):
		visible = false
	else:
		visible = true
		show()
	target_position = global_position
	target_rotation = rotation
	_last_prop_pos = global_position
	
	_collision_shape = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = 25.0 
	_collision_shape.shape = circle
	add_child(_collision_shape)
	
	# print("[BATTLE] Colisión normalizada: ", name)

	var junk = ["HealthBar", "ShieldBar", "HP", "SH", "Health", "Shield"]
	for j in junk:
		var n = get_node_or_null(j)
		if n: n.visible = false; n.queue_free()
	
	if not _ui_wrapper:
		# v300.30: El HUD ahora es un componente independiente (EntityHUD.gd)
		var hud_script = EntityHUDScript
		if hud_script:
			_ui_wrapper = hud_script.new()
			_ui_wrapper.setup(self)
			_ui_wrapper.top_level = false
			_ui_wrapper.name = "HUD_Layer_Final"
			add_child(_ui_wrapper)

	if not _combat_text_layer:
		_combat_text_layer = Node2D.new()
		_combat_text_layer.name = "CombatTextLayer"
		_combat_text_layer.z_index = 100
		add_child(_combat_text_layer)
	
	# v190.90: SISTEMA DE RECORTE Y ANIMACIÓN NAVE-1 (Phoenix)
	# Si somos una nave (no enemigo), configuramos el sprite.
	if !is_in_group("enemies"):
		_setup_ship_visuals()
	else:
		_setup_enemy_visuals()
	
	if name_tag:
		if name_tag.get_parent() != _ui_wrapper: name_tag.reparent(_ui_wrapper)
		name_tag.visible = _should_show_name_tag()
		name_tag.anchor_left = 0.0
		name_tag.anchor_top = 0.0
		name_tag.anchor_right = 0.0
		name_tag.anchor_bottom = 0.0
		name_tag.grow_horizontal = Control.GROW_DIRECTION_BOTH
		name_tag.grow_vertical = Control.GROW_DIRECTION_BOTH
		name_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	if is_in_group("enemies") and is_instance_valid(_ui_wrapper):
		_ui_wrapper.visible = false
	
	_update_tags()
	
	# v235.36: Sincronía Visual de Habilidades
	if NetworkManager.has_signal("remote_skill_used"):
		NetworkManager.remote_skill_used.connect(_on_remote_skill_used)
	
	# v266.985: Suscripción a acciones especiales de enemigos
	if NetworkManager.has_signal("enemy_action"):
		NetworkManager.enemy_action.connect(_on_enemy_action)
	
	# v268.800: Sincronía visual de AURAS
	if NetworkManager.has_signal("enemy_aura"):
		NetworkManager.enemy_aura.connect(_on_enemy_aura)
	if NetworkManager.has_signal("enemy_aura_tick"):
		NetworkManager.enemy_aura_tick.connect(_on_enemy_aura_tick)

var active_auras: Dictionary = {} # v268.800: { mId: Sprite2D }
var _active_survival_dome: Dictionary = {} # v268.825: Datos de la mecanica Survival Dome activa


var last_draw_hp: float = -1.0
var last_draw_sh: float = -1.0
var sync_lock_timer: float = 0.0
var is_teleporting: bool = false # v3.1: Bloquear interpolación en saltos instantáneos

func activate_sync_lock(duration: float = 2.5):
	sync_lock_timer = duration
	print("[NET] Bloqueo de Sincronía activado por ", duration, "s")

# v3.2: Teletransporte Autoritativo Instantáneo (Anti-Lerp)
func teleport_to(new_pos: Vector2):
	if has_meta("_active_pull_tween"):
		var pt = get_meta("_active_pull_tween")
		if is_instance_valid(pt) and pt.is_valid():
			pt.kill()
		remove_meta("_active_pull_tween")
	is_teleporting = true
	# 0. Destello fijo en el punto de SALIDA (antes de mover para capturar la coordenada)
	_spawn_blink_vfx(global_position, "out")
	# 1. Ocultar ANTES de mover para que no se vea ningún frame de tránsito
	modulate.a = 0.0
	if is_instance_valid(_3d_model): _3d_model.visible = false
	if is_instance_valid(accessory_pivot_3d): accessory_pivot_3d.visible = false
	if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = false
	# 2. Teletransporte instantáneo (ambos valores)
	global_position = new_pos
	target_position = new_pos
	# 3. Re-aparecer después de ~4 frames (tiempo óptimo para percepción visual del warp)
	var tw = create_tween()
	tw.tween_interval(0.07)
	var cb_show = func():
		modulate.a = 1.0
		if is_instance_valid(_3d_model): _3d_model.visible = true
		if is_instance_valid(accessory_pivot_3d): accessory_pivot_3d.visible = true
		if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = true
		# Destello fijo en la coordenada exacta de LLEGADA
		_spawn_blink_vfx(global_position, "in")
		_trigger_hit_flash(Color(2.2, 1.6, 0.6))
	tw.tween_callback(cb_show)
	tw.tween_interval(0.4)
	var cb_teleport = func():
		is_teleporting = false
	tw.tween_callback(cb_teleport)

func _process(delta):
	# v320.10: Decrementar debuffs en tiempo real a 60+ FPS para suavidad visual
	if not debuffs.is_empty():
		var changed = false
		var keys = debuffs.keys()
		for key in keys:
			if debuffs.has(key):
				var d = debuffs[key]
				d.time_left -= delta
				if d.time_left <= 0:
					debuffs.erase(key)
					changed = true
		if changed:
			debuffs_updated.emit()

	if reflect_timer > 0:
		reflect_timer -= delta

	_update_taunt_link_vfx(delta)

	# v903.3: Ventana de vulnerabilidad (El Juicio del Coloso)
	if vulnerability_timer > 0.0:
		vulnerability_timer -= delta
		if is_instance_valid(_vuln_ring_3d):
			_vuln_ring_3d.rotation.y += delta * 2.4
			var v_pulse = 1.0 + 0.07 * sin(Time.get_ticks_msec() * 0.012)
			_vuln_ring_3d.scale = Vector3(v_pulse, 1.0, v_pulse)
		if vulnerability_timer <= 0.0:
			vulnerability_timer = 0.0
			vulnerability_mult = 1.0
			status_effects["vulnerable"] = false
			_clear_vulnerability_visual()
			if debuffs.has("vulnerable"):
				debuffs.erase("vulnerable")
				debuffs_updated.emit()
	
	if sync_lock_timer > 0:
		sync_lock_timer -= delta

	if _dash_timer > 0.0:
		_dash_timer -= delta
		if _dash_timer <= 0.0 or is_dead:
			_dash_timer = 0.0
			_dash_speed_bonus = 0.0
			_reapply_temp_speed_bonus()
			_fade_and_clear_hyper_vfx()

	if _turbo_active:
		_turbo_elapsed += delta
		var total_turbo_sec = float(_turbo_cfg.get("totalSec", 4.0))
		if _turbo_elapsed >= total_turbo_sec or is_dead:
			_turbo_active = false
			_turbo_elapsed = 0.0
			_turbo_speed_bonus = 0.0
			_reapply_temp_speed_bonus()
			_fade_and_clear_turbo_vfx()
		else:
			_turbo_speed_bonus = _eval_progressive_turbo_bonus(_turbo_cfg, _turbo_elapsed)
			_reapply_temp_speed_bonus()
			if is_instance_valid(_turbo_vfx_node):
				var max_s: float = maxf(1.0, float(_turbo_cfg.get("maxSpeed", 250.0)))
				var ratio: float = clampf(_turbo_speed_bonus / max_s, 0.16, 1.0)
				var elapsed_ms: float = _turbo_elapsed * 1000.0
				var ru_ms: float = maxf(0.0, float(_turbo_cfg.get("rampUpMs", 1500.0)))
				var hm_ms: float = maxf(0.0, float(_turbo_cfg.get("holdMaxMs", 500.0)))
				var rd_ms: float = maxf(0.0, float(_turbo_cfg.get("rampDownMs", 2000.0)))
				var phase_val: float = 1.0
				if ru_ms > 1.0 and elapsed_ms < ru_ms:
					phase_val = lerpf(0.0, 0.65, clampf(elapsed_ms / ru_ms, 0.0, 1.0))
				elif elapsed_ms < ru_ms + hm_ms:
					phase_val = 1.0
				else:
					var dn_r: float = clampf((elapsed_ms - ru_ms - hm_ms) / maxf(1.0, rd_ms), 0.0, 1.0)
					phase_val = lerpf(1.35, 2.0, dn_r)
				if _turbo_vfx_node.has_method("set_turbo_state"):
					_turbo_vfx_node.set_turbo_state(ratio, phase_val)
				elif _turbo_vfx_node.has_method("set_power"):
					_turbo_vfx_node.set_power(ratio)
	
	# v311.2: Calcular visibilidad en pantalla antes de procesar visuales costosos
	var screen_visible = true
	var is_cam_target = has_meta("is_camera_target") and bool(get_meta("is_camera_target"))
	if is_cam_target:
		# Si la entidad es el objetivo actual de la cámara de redes sociales, no aplicar culling
		screen_visible = true
	elif not is_in_group("player"): # El jugador local siempre se considera visible
		var local_player = _get_player_node()
		if is_instance_valid(local_player):
			var vision_r = 1300.0
			if "vision_range" in local_player:
				vision_r = local_player.vision_range
			else:
				# Fallback
				if "current_ship_id" in local_player and GameConstants.SHIP_MODELS:
					for ship in GameConstants.SHIP_MODELS:
						if ship.id == local_player.current_ship_id:
							vision_r = float(ship.get("vision", 1300.0))
							break
			var dist = target_position.distance_to(local_player.global_position)
			if dist > vision_r:
				screen_visible = false
		
		if screen_visible:
			var cam = _get_camera_2d()
			if cam:
				var screen_size = get_viewport_rect().size
				var cam_pos = cam.global_position
				var margin = 600.0
				# En modo PANEO (cámara libre sin orbitar), sin margen extra — solo lo que está en pantalla 2D
				var map_node = get_tree().get_first_node_in_group("map")
				if is_instance_valid(map_node):
					var fca = map_node.get("free_cam_active")
					var fom = map_node.get("free_orbit_mode")
					if fca == true and fom == false:
						margin = 0.0
				var diff = target_position - cam_pos # v311.4: Usar target_position para evitar desincronización por cortocircuito
				if abs(diff.x) > (screen_size.x / 2.0 + margin) or abs(diff.y) > (screen_size.y / 2.0 + margin):
					screen_visible = false

	# v311.3: Culling masivo de procesamiento para naves lejanas fuera de pantalla
	if not is_in_group("player"):
		if not screen_visible:
			# v1000.6: Prevenir penetración de montaña incluso fuera de pantalla
			if is_in_group("enemies") and not is_dead:
				_prevent_terrain_mountain_crossing_enemy(delta)
			# Actualizar posición física 2D de inmediato (evita que queden clavadas en 0,0) (v311.6)
			global_position = target_position
			rotation = target_rotation
			
			if is_instance_valid(world_root_3d) and world_root_3d.visible:
				world_root_3d.visible = false
			if is_instance_valid(_ui_wrapper) and _ui_wrapper.visible:
				_ui_wrapper.visible = false
			if is_instance_valid(name_tag) and name_tag.visible:
				name_tag.visible = false
			if is_instance_valid(_vfx_container_2d) and _vfx_container_2d.visible:
				_vfx_container_2d.visible = false
			if is_instance_valid(sprite) and sprite.visible:
				sprite.visible = false
			for jet in _3d_propulsion_jets:
				if is_instance_valid(jet):
					jet.stop_immediate()
			if is_instance_valid(_3d_propulsion) and _3d_propulsion.emitting:
				_3d_propulsion.emitting = false
			for p in _3d_propulsion_extra:
				if is_instance_valid(p) and p.emitting:
					p.emitting = false
			if is_instance_valid(_prop_sparks) and _prop_sparks.emitting:
				_prop_sparks.emitting = false
			for s in _prop_sparks_extra:
				if is_instance_valid(s) and s.emitting:
					s.emitting = false
			set_meta("_was_screen_visible", false)
			return # CORTOCIRCUITO COMPLETO: Salva 100% de cálculos en cada frame
		else:
			if get_meta("_was_screen_visible", true) == false:
				set_meta("_was_screen_visible", true)
				# v1000.6: Prevenir incrustación al entrar a pantalla
				if is_in_group("enemies") and not is_dead:
					_prevent_terrain_mountain_crossing_enemy(delta)
				# Posicionar inmediatamente para evitar teleportación tardía visual
				global_position = target_position
				rotation = target_rotation
			
			var should_entity_be_visible = not is_dead and not get_meta("is_pooled", false)
			if is_in_group("enemies") and (current_hp <= 0.0 or username == "" or username == "Unknown"):
				should_entity_be_visible = false
			visible = should_entity_be_visible
			
			# v416.5: Forzar visibilidad 3D sincronizada con el estado real de la entidad
			if is_instance_valid(world_root_3d):
				if not should_entity_be_visible:
					world_root_3d.visible = false
				elif is_burrowed and not _burrow_emerging:
					world_root_3d.visible = false
				elif get_node_or_null("/root/NetworkManager") and not NetworkManager.is_logged_in:
					world_root_3d.visible = false
				elif (_is_currently_invisible or _is_currently_camouflaged) and not _is_ally:
					world_root_3d.visible = _is_currently_camouflaged
				else:
					world_root_3d.visible = true
			if is_instance_valid(_ui_wrapper):
				if not is_visible_in_tree():
					_ui_wrapper.visible = false
				elif is_burrowed:
					_ui_wrapper.visible = false
				elif get_node_or_null("/root/NetworkManager") and not NetworkManager.is_logged_in:
					_ui_wrapper.visible = false
				elif (_is_currently_invisible or _is_currently_camouflaged) and not _is_ally:
					_ui_wrapper.visible = false
				elif get_meta("is_pooled", false):
					_ui_wrapper.visible = false
				elif is_in_group("enemies") and (current_hp <= 0.0 or username == "" or username == "Unknown"):
					_ui_wrapper.visible = false
				else:
					_ui_wrapper.visible = visible and not is_dead
			if is_instance_valid(_vfx_container_2d):
				if is_burrowed:
					_vfx_container_2d.visible = false
				elif get_node_or_null("/root/NetworkManager") and not NetworkManager.is_logged_in:
					_vfx_container_2d.visible = false
				elif (_is_currently_invisible or _is_currently_camouflaged) and not _is_ally:
					_vfx_container_2d.visible = _is_currently_camouflaged
				else:
					_vfx_container_2d.visible = true

	# v310.1: SINCRONIZACIÓN ATÓMICA TOTAL (Elimina efecto acordeón y restaura HUD)
	# 1. Interpolación de posición de red
	if not is_in_group("player") and not is_teleporting:
		var weight = 1.0 - pow(0.01, delta) # v310.2: Suavizado balanceado
		
		# v1000.6: Bloqueo de colisión de terreno 3D idéntico al jugador
		if is_in_group("enemies") and not is_dead:
			_prevent_terrain_mountain_crossing_enemy(delta)
			
		var prev_pos = global_position
		global_position = global_position.lerp(target_position, weight)
		if delta > 0.0:
			velocity = (global_position - prev_pos) / delta
		
		# Verificación de seguridad post-lerp para impedir micro-incrustaciones
		if is_in_group("enemies") and not is_dead:
			_ensure_outside_terrain_wall()
		
		# Suavizado de rotación respetando bloqueos tácticos
		var can_rotate = true
		if get_meta("is_locked", false) or get_meta("is_firing", false):
			can_rotate = false
			
		if can_rotate:
			var rot_factor = 0.2
			if is_in_group("enemies"):
				rot_factor = 0.1 # Suavizado orgánico original de enemigos
			var rot_weight = 1.0 - pow(1.0 - rot_factor, delta * 60.0)
			rotation = lerp_angle(rotation, target_rotation, rot_weight)
		
	# 2. Sincronía de UI y VFX (Solo si está en pantalla)
	if screen_visible:
		# Primero actualizamos la posición 3D para tener el world_root_3d en su lugar correcto
		_update_3d_root_sync()
		
		var is_single = get_meta("is_single_world", false)
		if not is_single:
			var current_map = _get_map_node()
			if is_instance_valid(current_map) and "sub_viewport" in current_map and is_instance_valid(current_map.sub_viewport):
				is_single = true
				set_meta("is_single_world", true)
				if "scale_factor" in current_map:
					set_meta("map_scale", current_map.scale_factor)
				if is_instance_valid(_ui_wrapper):
					_ui_wrapper.queue_redraw()
				_update_hud_offsets()
		
		var projected_pos_hud = global_position
		var projected_pos_vfx = Vector2.ZERO
		var has_projected = false
		var hud_3d_pos = Vector3.ZERO
		
		if is_single and is_instance_valid(world_root_3d):
			# Altura 3D del punto de anclaje del HUD.
			# Calibrada por tipo según la escala real del modelo.
			# Los offsets locales del name_tag y barras se restan encima de este punto.
			const HUD_HEIGHTS = {
				-1: 2.2,  # Jugador: altura en 3D del fuselaje de la nave
				1: 2.4, 2: 2.4, 3: 2.4, 4: 3.2, 5: 2.4,
				6: 3.0, 7: 2.4, 8: 2.4, 9: 2.4, 10: 2.4,
				11: 2.4, 12: 2.4, 13: 2.4,
				14: 2.6, 15: 2.8,
				101: 6.0, 102: 6.0, 103: 6.0, 104: 7.0,
				105: 7.2, 106: 7.2, 107: 7.2,
				110: 4.5,
				200: 4.0,
			}
			# Usar raw_entity_type primero (para "6-C"), si no, usar entity_type (para "6")
			var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
			var lookup_key = -1 if is_in_group("player") else entity_type
			var default_height = HUD_HEIGHTS.get(lookup_key, 6.5 if entity_type >= 101 else 2.4)
			var hud_height_3d: float = float(enemy_cfg.get("hudHeight", default_height))
			# Si es un Boss escalado y no tiene hudHeight explícito, escalar la altura proporcionalmente
			if not enemy_cfg.has("hudHeight") and entity_type >= 101 and enemy_cfg.has("scale"):
				var cfg_scale = float(enemy_cfg.scale)
				if cfg_scale > 6.0:
					hud_height_3d = default_height * (cfg_scale / 6.0)
			
			# Auto-adaptación dinámica a la altura real del modelo 3D instanciado si existe AABB
			if is_instance_valid(_3d_model) and _3d_model.has_meta("model_aabb_size"):
				var aabb_sz = _3d_model.get_meta("model_aabb_size", Vector3.ZERO)
				if aabb_sz.y > 0.0:
					var model_h_3d = aabb_sz.y * _3d_model.scale.y
					var can_float_check = bool(enemy_cfg.get("canFloat", true)) if is_in_group("enemies") else true
					var calc_top = (model_h_3d * 0.55) if can_float_check else (model_h_3d * 1.02)
					hud_height_3d = maxf(hud_height_3d, calc_top)
			
			hud_3d_pos = world_root_3d.global_position + Vector3(0, hud_height_3d, 0)
			projected_pos_hud = _project_3d_pos_to_2d(hud_3d_pos)
			if is_instance_valid(_vfx_container_2d) and _vfx_container_2d.get_child_count() > 0:
				projected_pos_vfx = _project_3d_pos_to_2d(world_root_3d.global_position)
			else:
				projected_pos_vfx = global_position
			has_projected = true
		
		if is_instance_valid(_ui_wrapper):
			var nm = get_node_or_null("/root/NetworkManager")
			var hud_behind = false
			if has_projected and is_instance_valid(_cached_camera_3d):
				if _cached_camera_3d.is_position_behind(hud_3d_pos):
					hud_behind = true
				elif is_instance_valid(_cached_sub_viewport) and _cached_sub_viewport.size.x > 0 and _cached_sub_viewport.size.y > 0:
					var sv_px = _cached_camera_3d.unproject_position(hud_3d_pos)
					var vp_sz = Vector2(_cached_sub_viewport.size)
					if sv_px.x < -120.0 or sv_px.x > vp_sz.x + 120.0 or sv_px.y < -80.0 or sv_px.y > vp_sz.y + 10.0:
						hud_behind = true
			if nm and not nm.is_logged_in:
				_ui_wrapper.visible = false
			elif get_meta("is_pooled", false):
				_ui_wrapper.visible = false
			elif is_burrowed or _burrow_emerging:
				_ui_wrapper.visible = false
			elif in_strange_dimension and not is_in_group("player"):
				_ui_wrapper.visible = false
			elif (_is_currently_invisible or _is_currently_camouflaged) and not _is_ally:
				_ui_wrapper.visible = false
			elif is_in_group("enemies") and (current_hp <= 0.0 or username == "" or username == "Unknown"):
				_ui_wrapper.visible = false
			elif hud_behind:
				_ui_wrapper.visible = false
			else:
				_ui_wrapper.visible = visible and not is_dead
			_ui_wrapper.global_position = projected_pos_hud
			_update_hud_zoom_scale(hud_3d_pos if has_projected else Vector3.ZERO)
			if name_tag:
				name_tag.visible = _ui_wrapper.visible and _should_show_name_tag()
				_update_hud_offsets()
		_sync_combat_text_layer()
		
		# 3. Resto de efectos (ya se llamó _update_3d_root_sync arriba)
		_update_3d_shield(delta) # Aquí se procesa la invulnerabilidad
		_update_reflect_aura(delta)
		_update_hit_flash(delta)
		
		if is_instance_valid(_vfx_container_2d):
			if is_single and has_projected:
				_vfx_container_2d.global_position = projected_pos_vfx
			else:
				_vfx_container_2d.position = Vector2.ZERO
	else:
		# v311.2: Culling proactivo cuando está fuera de pantalla
		if is_instance_valid(world_root_3d):
			world_root_3d.visible = false
		if is_instance_valid(_ui_wrapper):
			_ui_wrapper.visible = false
		if is_instance_valid(_combat_text_layer):
			_combat_text_layer.visible = false
		if is_instance_valid(_vfx_container_2d):
			_vfx_container_2d.visible = false

	# v268.70: Feedback visual de estados alterados (Soporte 2.5D)
	if not is_dead:
		# v410.3: Forzar status_effects["polymorphed"] desde el flag autoritativo ANTES de calcular colores
		# Esto evita que ticks de movimiento (playerMoved) reactiven poly después de que playerStatSync lo apagó
		status_effects["polymorphed"] = _poly_authoritative
		var is_affected = status_effects.get("stunned", false) or status_effects.get("frozen", false) or status_effects.get("polymorphed", false) or debuffs.has("stun") or debuffs.has("freeze") or debuffs.has("poly")
		var is_poly = status_effects.get("polymorphed", false)
		
		# v450: Detección estética de debuffs (Veneno: Verdecito, Sangrado: Rojito, Slow: Celestito)
		var is_poisoned = status_effects.get("poisoned", false) or debuffs.has("poison") or poison_timer > 0.0
		var is_bleeding = status_effects.get("bleeding", false) or debuffs.has("bleed") or bleed_timer > 0.0
		var is_slowed = status_effects.get("slowed", false) or debuffs.has("slow") or slow_timer > 0.0 or (has_method("get") and get("slow_points") != null and float(get("slow_points")) > 1.0)
		
		var target_state_color = Color(1, 1, 1, 1)
		if is_affected:
			target_state_color = Color(1.5, 1.5, 3.5, 1.0) # Azul eléctrico de CC
		elif is_poisoned:
			target_state_color = Color(0.55, 1.10, 0.55, 1.0) # Verdecito sutil
		elif is_bleeding:
			target_state_color = Color(1.15, 0.55, 0.55, 1.0) # Rojito sutil
		elif is_slowed:
			target_state_color = Color(0.55, 0.85, 1.15, 1.0) # Celestito frío
		
		if is_instance_valid(sprite):
			var alpha_val = 1.0
			if _is_currently_invisible or _is_currently_camouflaged:
				alpha_val = 0.5 if _is_ally else (0.3 if _is_currently_camouflaged else 0.0)
			var desired_color = Color(target_state_color.r, target_state_color.g, target_state_color.b, alpha_val)
			sprite.modulate = sprite.modulate.lerp(desired_color, 0.15)
		
		# v268.77: Tinte para modelos 3D y soporte para transformación de Polimorfia (Cubo 3D)
		if is_instance_valid(_3d_model):
			var poly_cube = _3d_model.get_node_or_null("PolymorphCube")
			if is_poly:
				# Ocultar todos los hijos de _3d_model excepto el cubo
				for child in _3d_model.get_children():
					if child.name != "PolymorphCube":
						child.visible = false
				
				# Instanciar el cubo si no existe
				if not poly_cube:
					poly_cube = MeshInstance3D.new()
					poly_cube.name = "PolymorphCube"
					var box = BoxMesh.new()
					box.size = Vector3(1.2, 1.2, 1.2)
					poly_cube.mesh = box
					
					var mat = StandardMaterial3D.new()
					mat.albedo_color = Color(0.1, 0.75, 1.0, 0.9)
					mat.emission_enabled = true
					mat.emission = Color(0.0, 0.6, 1.0)
					mat.emission_energy_multiplier = 3.5
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					poly_cube.material_override = mat
					
					_3d_model.add_child(poly_cube)
					
					# Tween de entrada (aparición)
					poly_cube.scale = Vector3.ZERO
					var tw_in = poly_cube.create_tween()
					tw_in.tween_property(poly_cube, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
					
					# Obtener duración exacta: desde poly_timer si somos jugador, o desde debuffs
					var cube_duration = 4.0
					if has_method("get") and get("poly_timer") != null:
						cube_duration = max(0.1, float(get("poly_timer")))
					elif debuffs.has("poly"):
						cube_duration = max(0.1, debuffs["poly"].get("time_left", 4.0))
					
					# Programar destrucción exacta con tween de salida
					poly_cube.set_meta("_exit_tween_running", true)
					var exit_delay = max(0.0, cube_duration - 0.25)
					var tw_exit = poly_cube.create_tween()
					tw_exit.tween_interval(exit_delay)
					tw_exit.tween_property(poly_cube, "scale", Vector3.ZERO, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
					var self_ref: WeakRef = weakref(self)
					tw_exit.tween_callback(func():
						if is_instance_valid(poly_cube):
							poly_cube.remove_meta("_exit_tween_running")
							poly_cube.queue_free()
						# Restaurar visibilidad de los hijos originales
						var ent = self_ref.get_ref()
						if is_instance_valid(ent) and is_instance_valid(ent._3d_model):
							for child in ent._3d_model.get_children():
								if child.name != "PolymorphCube":
									child.visible = true
					)
				else:
					poly_cube.visible = true
					# Rotación táctica lenta del cubo en 3D
					poly_cube.rotate_y(delta * 2.0)
					poly_cube.rotate_x(delta * 0.5)
			else:
				# Si ya no estamos polimorfizados, destruir el cubo inmediatamente
				# y restaurar la visual de la nave sin esperar al Tween.
				if poly_cube:
					poly_cube.queue_free()
				
				for child in _3d_model.get_children():
					if child.name != "PolymorphCube":
						child.visible = true
				
				if in_strange_dimension and not is_in_group("player"):
					if not _strange_dimension_material:
						_strange_dimension_material = StandardMaterial3D.new()
						_strange_dimension_material.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
						_strange_dimension_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						_strange_dimension_material.albedo_color = Color(0.68, 0.2, 0.98, 0.28)
						_strange_dimension_material.cull_mode = BaseMaterial3D.CULL_DISABLED
					_apply_material_recursive(_3d_model, _strange_dimension_material, false)
					if is_instance_valid(name_tag): name_tag.visible = false
					if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = false
					_apply_material_recursive(_3d_model, null, true)
				elif _is_currently_invisible or _is_currently_camouflaged:
					if not _stealth_material:
						_stealth_material = StandardMaterial3D.new()
						_stealth_material.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
						_stealth_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						_stealth_material.albedo_color = Color(0.15, 0.65, 0.95, 0.28)
					_apply_material_recursive(_3d_model, _stealth_material, false)
					if not is_selected and not is_hovered and _flash_timer <= 0.01:
						_apply_material_recursive(_3d_model, null, true)
					
					# Si tiene aros equipados, ocultar también sus visuales de soporte
					var manager = _get_spheres_manager()
					if manager and "spheres_data" in manager:
						pass
				else:
					# Restaurar material original del modelo 3D (para no tapar texturas)
					_apply_material_recursive(_3d_model, null, false)
					_restore_default_overlay()
	
	if is_dead:
		if _ui_wrapper: _ui_wrapper.visible = false
		if is_instance_valid(_combat_text_layer): _combat_text_layer.visible = false
		if _reflect_aura: _reflect_aura.visible = false
		if is_instance_valid(world_root_3d): world_root_3d.visible = false
		visible = false; return

	if is_burrowed and not _burrow_emerging:
		visible = false
		if _ui_wrapper: _ui_wrapper.visible = false
		return

	if _burrow_emerging:
		# Durante la emergencia, mantener oculto el 2D hasta que suba; el 3D anima su altura
		if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = false
		visible = false
		return

	if is_in_group("player"):
		var nm_p = get_node_or_null("/root/NetworkManager")
		if not nm_p or nm_p.is_logged_in:
			visible = true; show()
	
	# Sigilo: mantener el HUD al día cada frame. Se recalcula quién puede verme
	# (por si entré a un grupo/flota después) y se re-aplica la opacidad plena
	# de barras, números, tag, flota y rol para esos aliados.
	if _is_currently_invisible or _is_currently_camouflaged:
		if _compute_stealth_ally_status() != _is_ally:
			_update_invisibility_visuals(_is_currently_invisible, _is_currently_camouflaged)
		else:
			_sync_stealth_hud_opacity()

	# v219.65: Redibujado Inteligente (Interpolación mejorada y rápida basada en delta)
	var speed_hp = max(abs(current_hp - _display_hp) * 15.0, max_hp * 0.5)
	_display_hp = move_toward(_display_hp, current_hp, speed_hp * delta)
	
	var speed_sh = max(abs(current_shield - _display_shield) * 15.0, max_shield * 0.5)
	_display_shield = move_toward(_display_shield, current_shield, speed_sh * delta)
	
	if abs(_display_hp - last_draw_hp) > 0.05 or abs(_display_shield - last_draw_sh) > 0.05:
		queue_redraw()
		if _ui_wrapper: _ui_wrapper.queue_redraw()
		last_draw_hp = _display_hp
		last_draw_sh = _display_shield
	
	_update_animations()
	_update_auras(delta)
	
	if not _active_survival_dome.is_empty():
		if is_dead:
			var old_d = _active_survival_dome.get("dome_3d")
			if is_instance_valid(old_d): old_d.queue_free()
			var old_dd = _active_survival_dome.get("danger_disc")
			if is_instance_valid(old_dd): old_dd.queue_free()
			_active_survival_dome.clear()
		else:
			_active_survival_dome.time_elapsed += delta
			var dome_3d_ref = _active_survival_dome.get("dome_3d")
			if is_instance_valid(dome_3d_ref):
				var fire_r3d = _active_survival_dome.get("fire_r3d", 1.0)
				var progress = clamp(_active_survival_dome.time_elapsed / _active_survival_dome.duration, 0.0, 1.0)
				var current_r = fire_r3d * progress
				var danger_disc = _active_survival_dome.get("danger_disc")
				if not is_instance_valid(danger_disc) and dome_3d_ref.has_meta("danger_disc"):
					danger_disc = dome_3d_ref.get_meta("danger_disc")
				if is_instance_valid(danger_disc) and danger_disc.mesh is CylinderMesh:
					danger_disc.mesh.top_radius = max(current_r, 0.01)
					danger_disc.mesh.bottom_radius = max(current_r, 0.01)
				var safe_node = dome_3d_ref.get_node_or_null("SafeDome3D")
				if is_instance_valid(safe_node):
					var pulse = 1.0 + sin(Time.get_ticks_msec() * 0.007) * 0.08
					safe_node.scale = Vector3(pulse, 1.0, pulse)
					var safe_disc = safe_node.get_meta("safe_disc") if safe_node.has_meta("safe_disc") else null
					if is_instance_valid(safe_disc) and safe_disc.material_override:
						var alpha = 0.2 + sin(Time.get_ticks_msec() * 0.005) * 0.12
						safe_disc.material_override.albedo_color.a = alpha
						safe_disc.material_override.emission_energy_multiplier = 1.5 + sin(Time.get_ticks_msec() * 0.005) * 1.0

	# OPTIMIZACIÓN MASIVA: Pausar/Intercalar SubViewport de entidades según visibilidad, rol y distancia
	if _cached_viewport:
		if screen_visible:
			if is_in_group("player") or entity_type >= 100: # Jugador local y Bosses actualizan en cada frame
				_cached_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			else:
				# LOD temporal adaptativo según distancia al jugador local para reducir updates transparentes
				var player = _get_player_node()
				var modulo = 2
				if is_instance_valid(player):
					var dist = global_position.distance_to(player.global_position)
					if dist > 600.0:
						modulo = 6 # ~10 FPS si está muy lejos
					elif dist > 300.0:
						modulo = 4 # ~15 FPS a distancia media
					else:
						modulo = 2 # ~30 FPS de cerca
						
				var frame = Engine.get_frames_drawn()
				if (frame + name.hash()) % modulo == 0:
					_cached_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				else:
					_cached_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		else:
			_cached_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

	# v302.2: Actualización visual de Outline y reset para el siguiente frame
	_update_hover_visuals(is_hovered)
	is_hovered = false
	_update_selection_visuals()

	# v219.98: FÍSICAS 3D DINÁMICAS (BANKING + BOBBING + ÓRBITA)
	if is_instance_valid(_3d_model) and screen_visible:
		# 1. BALANCEO (BOBBING)
		# Usar raw_entity_type primero (para "6-C"), si no, usar entity_type (para "6")
		var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
		var can_float = bool(enemy_cfg.get("canFloat", true))
		if can_float:
			_3d_model.position.y = sin(Time.get_ticks_msec() * 0.002) * 0.12
		else:
			_3d_model.position.y = 0.0
		_3d_model.position.x = 0.0
		_3d_model.position.z = 0.0
		
		# 2. CÁLCULO DE INCLINACIÓN (BANKING)
		var rot_diff = angle_difference(_last_rot2d, rotation)
		_bank_target = clamp(rot_diff * 25.0, -0.7, 0.7)
		_bank_current = lerp(_bank_current, _bank_target, 0.1)
		
		# 3. ROTACIÓN DE LA NAVE
		# v1002.0: El morro se alinea con el movimiento 3D REAL del mapa.
		# La posición 3D mapea (x, y) -> (x, y * correction_z), por lo que a 45°
		# el ángulo 3D no coincide con el ángulo 2D (hasta ~9.7° de desvío).
		# v400.700: Durante el hundimiento (burrow dive) la rotación queda congelada
		# apuntando al target para que no se vea girando mientras entra bajo tierra.
		if not _burrow_lock_free_rotation:
			var map_node = _get_map_node()
			var cz: float = 1.41421356
			if is_instance_valid(map_node) and "correction_z" in map_node:
				cz = float(map_node.correction_z)

			# Dirección real del movimiento en el plano XZ 3D -> yaw exacto.
			var target_yaw: float = -atan2(sin(rotation) * cz, cos(rotation))

			# Inclinación (banking): roll en X y cabeceo en Z.
			var bank_roll: float = absf(_bank_current) * 0.12
			var bank_pitch: float = -_bank_current * 0.4
			_3d_model.rotation.x = bank_roll
			_3d_model.rotation.z = bank_pitch
			_3d_model.rotation.y = target_yaw

			# v1002.0: En orden YXZ, pitch+roll desvían levemente el morro en el
			# plano XZ (~1.4° con el banking máximo). Se mide el eje +X resultante
			# y se corrige el yaw para que la nave apunte 100% a su trayectoria.
			var fwd := _3d_model.basis.x
			var heading := atan2(-fwd.z, fwd.x)
			_3d_model.rotation.y += angle_difference(heading, target_yaw)
		
		# Propulsión 3D: encendido orgánico tipo plasma/fuego (Solo naves de jugadores, nunca enemigos/bosses)
		if not is_in_group("enemies") and (not _3d_propulsion_jets.is_empty() or is_instance_valid(_3d_propulsion)):
			var spd := 0.0
			if is_in_group("player"):
				spd = velocity.length()
			else:
				var dist = _last_prop_pos.distance_to(global_position)
				if delta > 0.0 and dist < 2000.0:
					spd = dist / delta
				elif velocity.length() > 0.0:
					spd = velocity.length()
				_last_prop_pos = global_position
			
			var intensity = 0.0 if is_dead else clamp(spd / PROPULSION_RAMP_SPEED, 0.0, 1.0)
			intensity = smoothstep(0.0, 1.0, intensity)
			_prop_ignition = lerp(_prop_ignition, intensity, 1.0 - exp(-9.0 * delta))
			# Color SIEMPRE por stats de velocidad (estable al acelerar/desacelerar/slow)
			if not is_dead:
				var tier = _propulsion_color_tier(_get_propulsion_stats_speed())
				if tier != _prop_color_tier:
					_prop_color_tier = tier
					for jet in _3d_propulsion_jets:
						if is_instance_valid(jet):
							jet.set_tier(tier)
					if is_instance_valid(_prop_proc_mat):
						_prop_proc_mat.color_ramp = _get_prop_tier_ramp(tier)
			# Pulso premium dorado (solo tier 4) + atenuación si la nave está en sigilo/camuflaje
			var pulse := 1.0
			if _prop_color_tier == 4 and not is_dead:
				var t := Time.get_ticks_msec() * 0.001
				pulse = 1.0 + sin(t * 7.0) * 0.10 + sin(t * 13.0) * 0.05
			var stealth_mult := 0.35 if (_is_currently_invisible or _is_currently_camouflaged) else 1.0
			if not _3d_propulsion_jets.is_empty():
				var eff_ign := 0.0 if is_dead else _prop_ignition
				for jet in _3d_propulsion_jets:
					if is_instance_valid(jet):
						jet.set_ignition(eff_ign, pulse, stealth_mult)
			else:
				if is_instance_valid(_prop_mesh_mat):
					var a = _prop_ignition * stealth_mult
					if _prop_color_tier == 4 and not is_dead:
						_prop_mesh_mat.albedo_color = Color(pulse, pulse * 0.9, pulse * 0.75, a)
					else:
						_prop_mesh_mat.albedo_color = Color(1.0, 1.0, 1.0, a)
				if is_instance_valid(_3d_propulsion):
					_3d_propulsion.scale = Vector3.ONE
					_3d_propulsion.amount_ratio = 1.0
					_3d_propulsion.emitting = _prop_ignition > 0.02
				for p in _3d_propulsion_extra:
					if is_instance_valid(p):
						p.emitting = _prop_ignition > 0.02
			# Chispas premium: SOLO activas en el tier dorado y con llama encendida
			if is_instance_valid(_prop_sparks):
				var spark_a := (_prop_ignition * stealth_mult) if (_prop_color_tier == 4 and not is_dead) else 0.0
				if is_instance_valid(_prop_spark_mat):
					_prop_spark_mat.albedo_color.a = spark_a
				_prop_sparks.emitting = spark_a > 0.05
				for s in _prop_sparks_extra:
					if is_instance_valid(s):
						s.emitting = spark_a > 0.05
		
		# 4. ACTUALIZAR ÓRBITA DE ESFERAS (Sincronización suave + Inventario)
		# El avance de ángulo y el posicionamiento se hacen en el bloque v235.69
		# con la velocidad y radio configurables (mismo patrón que Ataque Orbital).
		var is_auth = username == "Unknown" or username == ""
		
		# Buscamos el manager de esferas para saber qué está equipado
		var manager = _get_spheres_manager()
		
		for i in range(4):
			var s_node = _3d_spheres[i]
			if is_instance_valid(s_node):
				var pulse = 1.0 + sin(Time.get_ticks_msec() * 0.004 + i) * 0.04
				s_node.scale = Vector3(0.42, 0.42, 0.42) * pulse
				
				# LÓGICA DE EQUIPAMIENTO:
				var is_equipped = true # Por defecto visible (enemigos/NPCs)
				if manager and "spheres_data" in manager:
					if i < manager.spheres_data.size():
						is_equipped = manager.has_installed_sphere(i) if manager.has_method("has_installed_sphere") else (manager.spheres_data[i]["equipped"] != null)
					else:
						is_equipped = false # Si no existe la configuración para esta esfera, no se muestra
				
				# LÓGICA DE VISIBILIDAD DE ESFERAS (respectar configuración del usuario)
				var show_spheres = false
				if is_in_group("player"):
					show_spheres = SettingsManager.show_own_spheres
				else:
					show_spheres = SettingsManager.show_other_spheres
				
				s_node.visible = visible and not is_auth and is_equipped and show_spheres
		
		# --- MODO INSPECCIÓN (Rotación manual con Numpad) ---
		# v220.71: Solo permitir rotación en jugador local y persistir en memoria RAM
		var actual_model = _3d_model.get_child(0) if _3d_model.get_child_count() > 0 else null
		if is_instance_valid(actual_model) and is_in_group("player"):
			# Si no hay memoria para esta nave, tomar el valor actual como punto de partida
			if not _ship_rot_mem.has(current_ship_id):
				_ship_rot_mem[current_ship_id] = actual_model.rotation_degrees
			
			var m_rot = _ship_rot_mem[current_ship_id]
			if Input.is_key_pressed(KEY_KP_1): m_rot.x += 1
			if Input.is_key_pressed(KEY_KP_2): m_rot.x -= 1
			if Input.is_key_pressed(KEY_KP_4): m_rot.y += 1
			if Input.is_key_pressed(KEY_KP_5): m_rot.y -= 1
			if Input.is_key_pressed(KEY_KP_7): m_rot.z += 1
			if Input.is_key_pressed(KEY_KP_8): m_rot.z -= 1
			
			_ship_rot_mem[current_ship_id] = m_rot
			actual_model.rotation_degrees = m_rot
			
		# v235.69: Órbita individual de esferas (sin rotar el pivot, cada una se mueve por separado)
		# MISMO PATRÓN que Ataque Orbital (Projectile.gd): la posición se calcula en unidades 2D
		# del mundo (radio/velocidad configurables desde AdminDash) y se convierte a 3D con
		# scale_factor + correction_z del mapa, exactamente como los proyectiles orbitales.
		var overclock_orbit_mult: float = 2.6 if ult_overclock_timer > 0.0 else 1.0
		_spheres_angle += delta * _get_sphere_orbit_speed() * overclock_orbit_mult
		if is_instance_valid(accessory_pivot_3d):
			var map_node = _get_map_node()
			var sf: float = map_node.scale_factor if is_instance_valid(map_node) and "scale_factor" in map_node else 0.02
			var cz: float = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
			var orbit_r_2d = _get_sphere_orbit_radius()
			for _si in range(_3d_spheres.size()):
				var _s3d = _3d_spheres[_si]
				if is_instance_valid(_s3d):
					var _a = _spheres_angle + (_si * PI * 0.5)
					_s3d.position = Vector3(cos(_a) * orbit_r_2d * sf, 0.0, sin(_a) * orbit_r_2d * sf * cz)
		
		# Sincronización de visibilidad y anti-rotación del Sprite2D (Ocultar si es Lienzo Único)
		if is_instance_valid(sprite):
			sprite.rotation = -rotation
			sprite.visible = visible if not get_meta("is_single_world", false) else false
			
		_last_rot2d = rotation
	
	# v167.70: Removida la falsa regeneración local que generaba desincronizaciones y saltos con el servidor autoritativo

	
func _update_hud_zoom_scale(hud_pos_3d: Vector3 = Vector3.ZERO):
	if not is_instance_valid(_ui_wrapper):
		return
		
	var is_projected = get_meta("is_single_world", false) and is_instance_valid(world_root_3d)
	var final_scale = 1.0
	
	if is_projected and is_instance_valid(_cached_camera_3d):
		var cam3d = _cached_camera_3d
		var pos_for_dist = hud_pos_3d if hud_pos_3d != Vector3.ZERO else (world_root_3d.global_position + Vector3(0, 2.0, 0))
		var dist = cam3d.global_position.distance_to(pos_for_dist)
		const REF_DIST = 18.0
		var dist_ratio = REF_DIST / maxf(2.0, dist)
		# Escalado adaptativo suave con límites: crece en zoom cercano y se achica en lejano
		var raw_scale = pow(dist_ratio, 0.45)
		final_scale = clampf(raw_scale, 0.8, 1.35)
	elif is_projected:
		var current_map = _get_map_node()
		if is_instance_valid(current_map) and "fixed_cam_zoom" in current_map:
			var zoom_ratio = 0.35 / maxf(0.05, float(current_map.fixed_cam_zoom))
			var raw_scale = pow(zoom_ratio, 0.45)
			final_scale = clampf(raw_scale, 0.8, 1.35)
			
	_ui_wrapper.scale = Vector2(final_scale, final_scale)

func _update_hud_offsets():
	if is_instance_valid(_ui_wrapper):
		_ui_wrapper.global_rotation = 0.0
	
	if not is_instance_valid(name_tag):
		return
		
	var is_projected = get_meta("is_single_world", false) and is_instance_valid(world_root_3d)
	
	var tag_h = 16.0
	if name_tag is RichTextLabel:
		var ch = name_tag.get_content_height()
		if ch > 0: tag_h = float(ch)
		else: tag_h = name_tag.size.y
	else:
		tag_h = name_tag.size.y
	if tag_h <= 0.0: tag_h = 16.0
	
	var y_offset: float
	if is_projected:
		# Modo 3D: el contenedor ya está proyectado sobre el modelo.
		# Obtenemos el borde superior de las barras desde _ui_wrapper.
		var hud_top_y = -29.0
		if is_instance_valid(_ui_wrapper) and _ui_wrapper.has_method("get_hud_top_y"):
			hud_top_y = _ui_wrapper.get_hud_top_y()
		# El nombre queda exactamente a 3 píxeles de espacio libre por encima de la barra de vida
		y_offset = (hud_top_y - 3.0) - tag_h
	else:
		# Modo 2D clásico: offsets desde la base del sprite.
		if is_in_group("player"):
			y_offset = -55.0 - tag_h
		elif entity_type >= 101:
			y_offset = -200.0 - tag_h
		else:
			y_offset = -60.0 - tag_h
	
	name_tag.position.y = y_offset
	var tag_w = name_tag.size.x
	if name_tag is RichTextLabel:
		var cw = name_tag.get_content_width()
		if cw > 0: tag_w = maxf(tag_w, float(cw))
	if tag_w > 0.0:
		name_tag.position.x = -(tag_w / 2.0)

func _draw():
	# v268.825: Dibujo del Domo de Supervivencia (Survival Dome)
	# v268.810: Dibujo de soporte para cúpulas de energía (Wall Dome)
	for mId in active_auras:
		var a_data = active_auras[mId]
		if a_data.get("type") == "wall_dome":
			var radius = a_data.get("radius", 300.0)
			var pulse_val = sin(Time.get_ticks_msec() * 0.006)
			var pulse_radius = radius + pulse_val * 4.0
			
			# 1. Relleno semitransparente del escudo
			draw_circle(Vector2.ZERO, radius, Color(0.0, 0.4, 0.9, 0.06))
			
			# 2. Pared de energía (anillo principal de neón celeste)
			draw_arc(Vector2.ZERO, radius, 0, TAU, 90, Color(0.0, 0.7, 1.0, 0.7), 5.0, true)
			
			# 3. Efecto de onda/brillo exterior
			draw_arc(Vector2.ZERO, pulse_radius, 0, TAU, 90, Color(0.0, 0.9, 1.0, 0.25), 1.5, true)
			
			# 4. Líneas radiales de energía/campo de fuerza
			for i in range(8):
				var angle = (i * PI / 4.0) + (Time.get_ticks_msec() * 0.0002)
				var dir = Vector2.from_angle(angle)
				draw_line(dir * (radius - 12.0), dir * radius, Color(0.0, 0.8, 1.0, 0.6), 2.5, true)

	# v166.61: RENDERIZADO TACTICO (Glow & Visibility Fix)
	# v190.91: Si hay sprite cargado, ya no dibujamos el polígono base
	if is_instance_valid(sprite): return

	var poly_color = Color(1, 0.4, 0)
	var pts = PackedVector2Array()
	
	if is_in_group("player") or is_in_group("remote_players"):
		poly_color = Color(0, 0.8, 1) # Cyan Neón
		pts = PackedVector2Array([Vector2(22, 0), Vector2(-15, -15), Vector2(-10, 0), Vector2(-15, 15)])
		
		# Efecto de brillo exterior
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 1, 1, 0.4), 4.0)
		draw_colored_polygon(pts, poly_color)
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 1.5)
		return

	# ENEMIGOS: Siluetas Geométricas Distintas (No-Triángulos)
	match entity_type:
		1: # Enemigo 1
			poly_color = Color(1, 0.45, 0) 
			pts = PackedVector2Array([Vector2(12, 12), Vector2(-12, 12), Vector2(-12, -12), Vector2(12, -12)])
		6: # Enemigo 6 (Vértice)
			poly_color = Color(0, 0.5, 1)
			pts = PackedVector2Array([Vector2(20, 0), Vector2(14, -14), Vector2(0, -20), Vector2(-14, -14), Vector2(-20, 0), Vector2(-14, 14), Vector2(0, 20), Vector2(14, 14)])
		8: # Enemigo 8 (Charger)
			poly_color = Color(1, 0.8, 0)
			pts = PackedVector2Array([Vector2(15, -8), Vector2(15, 8), Vector2(0, 18), Vector2(-15, 8), Vector2(-15, -8), Vector2(0, -18)])
		4: # Lord Titán
			poly_color = Color(1, 0, 0.5)
			pts = PackedVector2Array([Vector2(25, -12), Vector2(25, 12), Vector2(12, 25), Vector2(-12, 25), Vector2(-25, 12), Vector2(-25, -12), Vector2(-12, -25), Vector2(12, -25)])
		10: # Ancient Boss
			poly_color = Color(1, 0, 0)
			pts = PackedVector2Array([Vector2(35, 0), Vector2(8, -8), Vector2(0, -35), Vector2(-8, -8), Vector2(-35, 0), Vector2(-8, 8), Vector2(0, 35), Vector2(8, 8)])
		11: # Mechanic Boss
			poly_color = Color(0.7, 0, 1)
			pts = PackedVector2Array([Vector2(60, 0), Vector2(20, -50), Vector2(-40, -40), Vector2(-60, 0), Vector2(-40, 40), Vector2(20, 50)])
		5: # Enemigo 5
			poly_color = Color(0.5, 1, 0)
			pts = PackedVector2Array([Vector2(18, 0), Vector2(0, -18), Vector2(-18, 0), Vector2(0, 18)])
		_: # Otros / Genéricos (Pentágono Cyan)
			poly_color = Color(0, 1, 1)
			pts = PackedVector2Array([Vector2(15, 0), Vector2(5, -15), Vector2(-15, -10), Vector2(-15, 10), Vector2(5, 15)])
	
	draw_colored_polygon(pts, poly_color)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 1.8)

# v300.30: HUD delegado a EntityHUD.gd


	

func get_visual_position() -> Vector2:
	if get_meta("is_single_world", false) and is_instance_valid(world_root_3d):
		return _project_3d_pos_to_2d(world_root_3d.global_position)
	return global_position

func _update_3d_root_sync():
	if is_instance_valid(world_root_3d) and get_meta("is_single_world", false):
		var pl = get_tree().get_first_node_in_group("player")
		if pl and pl.get("current_zone") == 100:
			world_root_3d.visible = false
			return
		var map_node = _get_map_node()
		var s_factor = map_node.scale_factor if is_instance_valid(map_node) else 0.02
		var correction_z = map_node.correction_z if is_instance_valid(map_node) else 1.41421356
		world_root_3d.position.x = global_position.x * s_factor
		world_root_3d.position.z = global_position.y * s_factor * correction_z
		
		var base_y = 1.0
		if entity_type >= 101 and not is_in_group("player"):
			# Usar raw_entity_type primero (para "6-C"), si no, usar entity_type (para "6")
			var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
			base_y = float(enemy_cfg.get("posY", 1.0))
		elif is_in_group("player"):
			var ship_idx = get("current_ship_id") if get("current_ship_id") != null else 1
			if GameConstants and "SHIP_MODELS" in GameConstants and GameConstants.SHIP_MODELS is Array:
				for s_model in GameConstants.SHIP_MODELS:
					if str(s_model.get("id")) == str(ship_idx) and s_model.has("posY"):
						base_y = float(s_model.get("posY", 1.0))
						break
			
		world_root_3d.position.y = base_y + _burrow_y_offset + _ascension_y_offset
		
		# v416.5: Sincronización autoritativa y robusta de visibilidad 3D
		# NUNCA mostrar el modelo 3D si la entidad está oculta en 2D, muerta, en el pool o sin HP/nombre
		if not visible or is_dead or get_meta("is_pooled", false) or not is_visible_in_tree():
			world_root_3d.visible = false
		elif is_in_group("enemies") and (current_hp <= 0.0 or username == "" or username == "Unknown"):
			world_root_3d.visible = false
		elif is_burrowed and not _burrow_emerging:
			# Durante el viaje subterráneo el enemigo queda oculto; la grieta del BurrowVisual lo sustituye
			world_root_3d.visible = false
		elif is_teleporting:
			world_root_3d.visible = true
		elif _is_currently_invisible and not _is_ally:
			# Si somos invisibles y no somos aliados, ocultar completamente el canvas 3D
			world_root_3d.visible = false
		elif _is_currently_camouflaged and not _is_ally:
			world_root_3d.visible = true
		else:
			world_root_3d.visible = true

func reset_combat_timer():
	last_combat_time = Time.get_ticks_msec()

func is_in_combat() -> bool:
	return (Time.get_ticks_msec() - last_combat_time) < 10000

static func get_equipped_sphere_bonuses(ent_node: Node) -> Dictionary:
	var result := {
		"hp_flat": 0.0, "shield_flat": 0.0, "speed_flat": 0.0,
		"hp_pct": 0.0, "shield_pct": 0.0, "speed_pct": 0.0,
		"dmg_pct": 0.0, "heal_pct": 0.0
	}
	if not is_instance_valid(ent_node):
		return result
	var sm = ent_node.get_node_or_null("SpheresManager")
	if not is_instance_valid(sm) or not ("spheres_data" in sm):
		return result

	var ml = Engine.get_main_loop()
	var nm = ml.root.get_node_or_null("NetworkManager") if (ml is SceneTree) else null
	var sc = nm.get("server_config") if nm else null
	var config_spheres: Array = []
	if typeof(sc) == TYPE_DICTIONARY:
		var raw_cs = sc.get("shopItems", {}).get("spheres", [])
		if typeof(raw_cs) == TYPE_ARRAY:
			config_spheres = raw_cs

	for i in range(min(sm.spheres_data.size(), 4)):
		var sd = sm.spheres_data[i]
		if typeof(sd) != TYPE_DICTIONARY: continue
		var sphere = sd.get("sphere")
		if sphere == null or typeof(sphere) != TYPE_DICTIONARY:
			continue
		var sphere_id = str(sphere.get("id", ""))
		var master_stats = {}
		for ms in config_spheres:
			if typeof(ms) == TYPE_DICTIONARY and str(ms.get("id", "")) == sphere_id:
				master_stats = ms.get("stats", {})
				break
		if typeof(master_stats) != TYPE_DICTIONARY and typeof(master_stats) != TYPE_ARRAY:
			master_stats = {}
		if master_stats.is_empty():
			master_stats = sphere.get("stats", {})

		var parse_entry = func(key: String, val: float):
			match key:
				"hpMod": result.hp_flat += val
				"shieldMod": result.shield_flat += val
				"speedMod": result.speed_flat += val
				"hpPct", "hp_pct": result.hp_pct += val * 100.0 if abs(val) < 1.0 else val
				"shieldPct", "shield_pct": result.shield_pct += val * 100.0 if abs(val) < 1.0 else val
				"speedPct", "speed_pct": result.speed_pct += val * 100.0 if abs(val) < 1.0 else val
				"dmgPct", "dmg_pct": result.dmg_pct += val * 100.0 if abs(val) < 1.0 else val
				"healPct", "heal_pct": result.heal_pct += val * 100.0 if abs(val) < 1.0 else val

		if typeof(master_stats) == TYPE_DICTIONARY:
			for key in master_stats:
				parse_entry.call(str(key), float(master_stats[key]))
		elif typeof(master_stats) == TYPE_ARRAY:
			for entry in master_stats:
				if typeof(entry) == TYPE_DICTIONARY:
					parse_entry.call(str(entry.get("key", "")), float(entry.get("val", 0)))
	return result

func update_stats(data):
	if data.has("id"): entity_id = str(data.id)
	var raw = data.get("username", data.get("user", data.get("name", null)))
	if raw != null and str(raw) != "" and str(raw) != "Unknown": 
		username = str(raw)
	
	if data.has("status_effects"):
		status_effects = data.status_effects
		
		# v410.6: Si el tick de movimiento dice que polymorphed es false, actualizamos el flag autoritativo para evitar bloqueos
		var poly_in_movement = bool(status_effects.get("polymorphed", false))
		if not poly_in_movement and _poly_authoritative:
			_poly_authoritative = false
			_force_clear_poly_visual()
			if is_in_group("player"):
				set("is_polymorphed", false)
				set("poly_timer", 0.0)
				set("poly_can_move", true)
				set("poly_can_use_skills", true)
				if not _has_any_status_color():
					modulate = Color.WHITE
				
		status_effects["polymorphed"] = _poly_authoritative
		var srv_timers = data.get("statusTimers", {})
		if typeof(srv_timers) != TYPE_DICTIONARY:
			srv_timers = {}
		_refresh_debuffs_from_status_effects(srv_timers)
		if not bool(status_effects.get("provoked", false)) and _taunt_local_timer <= 0.0:
			taunt_target_id = ""
			_clear_taunt_link_vfx()
	if data.has("tauntTargetId"):
		var raw_tt = data.get("tauntTargetId")
		var next_tt: String = "" if (raw_tt == null or str(raw_tt) == "") else str(raw_tt)
		if next_tt != "":
			taunt_target_id = next_tt
			var srv_t = data.get("statusTimers", {})
			if typeof(srv_t) == TYPE_DICTIONARY and srv_t.has("provoked"):
				_taunt_local_timer = maxf(_taunt_local_timer, float(srv_t["provoked"]) / 1000.0)
		elif not bool(status_effects.get("provoked", false)):
			taunt_target_id = ""
			_taunt_local_timer = 0.0
			_clear_taunt_link_vfx()
	if data.has("polymorphed") or data.has("isPolymorphed"):
		# v410.3: SOLO estos campos (de playerStatSync) pueden cambiar el estado autoritativo de poly
		var p_active = bool(data.get("isPolymorphed", data.get("polymorphed", false)))
		_poly_authoritative = p_active
		status_effects["polymorphed"] = p_active
		if not p_active:
			# Limpiar visual de poly inmediatamente sin esperar al próximo frame
			_force_clear_poly_visual()
			if not _has_any_status_color():
				modulate = Color.WHITE

	if data.has("isSlowed"):
		status_effects["slowed"] = bool(data.isSlowed)
	if data.has("isBleeding"):
		status_effects["bleeding"] = bool(data.isBleeding)
	if data.has("isPoisoned"):
		status_effects["poisoned"] = bool(data.isPoisoned)
	if data.has("inStrangeDimension"):
		var in_sd = bool(data.inStrangeDimension)
		if in_strange_dimension != in_sd:
			_update_strange_dimension_visuals(in_sd)
	
	# v268.87: Capturar posición desde el paquete de stats para evitar rubber-banding
	if data.has("x"): target_position.x = _safe_float(data.x, target_position.x)
	if data.has("y"): target_position.y = _safe_float(data.y, target_position.y)
	if data.has("rot"): target_rotation = _safe_float(data.rot, target_rotation)
	
	if data.has("clanTag"):
		clan_tag = str(data.clanTag)
	if data.has("clanId"):
		set("clanId", data.clanId) # v245.92: Mantener ID para filtros de Minimap

	
	if data.has("pvpEnabled") and name_tag:
		pvp_status = !!data.pvpEnabled

	
	# v164.94: Sincronía de Popups de Daño (Antes de pisar los valores)
	var is_enemy_ent: bool = is_in_group("enemies")
	var is_remote_ent: bool = is_in_group("remote_players")
	var is_first_enemy_sync: bool = is_enemy_ent and not _has_synced_stats
	var is_first_remote_sync: bool = is_remote_ent and not _has_synced_stats
	if is_enemy_ent or is_remote_ent:
		_has_synced_stats = true

	var old_total = current_hp + current_shield
	var old_hp = current_hp
	var old_shield = current_shield
	
	# v191.70: PREDICCIÓN DE CLIENTE ANTI-PARPADEO (Shield/HP Stability)
	# Si somos el jugador local, ignoramos cambios minúsculos del server causados por latencia en combate
	var is_local = is_in_group("player")
	var in_combat = is_in_combat()
	var threshold = max(25.0, max_hp * 0.02) if in_combat else 0.0
	var lock_active = (is_local and sync_lock_timer > 0)
	var from_movement = bool(data.get("_from_movement", false))
	var block_enemy_up = (from_movement and is_in_group("enemies") and (Time.get_ticks_msec() - _last_local_hit_ms < 500))
	
	if data.has("isInvulnerable"):
		is_invulnerable = bool(data.isInvulnerable)
		# v269.182: Eliminado timer de 2s para sincronizar con la duración real del skill
	
	if data.has("hp") and not lock_active:
		var server_hp = _safe_float(data.get("hp"), current_hp)
		# Aceptar siempre si es primer sync del enemigo, si no es local, si la vida baja a <=0, si es una curación, o si supera el umbral de combate
		if is_first_enemy_sync or ((not is_local or server_hp <= 0 or server_hp > current_hp or abs(current_hp - server_hp) > threshold) and not (block_enemy_up and server_hp > current_hp)):
			current_hp = server_hp
			
	if (data.has("shield") or data.has("sh")) and not lock_active:
		var server_sh = _safe_float(data.get("shield", data.get("sh")), current_shield)
		# Aceptar siempre si es primer sync del enemigo, si no es local, si el escudo baja a <=0, si es una restauración, o si supera el umbral de combate
		if is_first_enemy_sync or ((not is_local or server_sh <= 0 or server_sh > current_shield or abs(current_shield - server_sh) > threshold) and not (block_enemy_up and server_sh > current_shield)):
			current_shield = server_sh
			
	if not is_in_group("player"):
		if data.has("maxHp"):
			max_hp = _safe_float(data.get("maxHp"), max_hp)
		elif is_first_enemy_sync:
			var t_key = str(data.get("type", raw_entity_type))
			var b_key = t_key.split("-")[0]
			var e_cfg = GameConstants.ENEMY_MODELS.get(t_key, GameConstants.ENEMY_MODELS.get(b_key, {}))
			max_hp = _safe_float(e_cfg.get("hp"), current_hp) if (typeof(e_cfg) == TYPE_DICTIONARY and e_cfg.has("hp")) else current_hp
		if data.has("maxShield") or data.has("maxSh"):
			max_shield = _safe_float(data.get("maxShield", data.get("maxSh")), max_shield)
		elif is_first_enemy_sync:
			var t_key_sh = str(data.get("type", raw_entity_type))
			var b_key_sh = t_key_sh.split("-")[0]
			var e_cfg_sh = GameConstants.ENEMY_MODELS.get(t_key_sh, GameConstants.ENEMY_MODELS.get(b_key_sh, {}))
			max_shield = _safe_float(e_cfg_sh.get("shield"), current_shield) if (typeof(e_cfg_sh) == TYPE_DICTIONARY and e_cfg_sh.has("shield")) else current_shield
	if is_first_enemy_sync or is_first_remote_sync:
		_display_hp = current_hp
		_display_shield = current_shield
	
	if data.has("speed") and not is_in_group("player"):
		speed = _safe_float(data.speed, speed)
	if not is_in_group("player") and not is_in_group("enemies"):
		if data.has("isSlowed"): status_effects["slowed"] = bool(data.isSlowed)
		if data.has("isStunned"): status_effects["stunned"] = bool(data.isStunned)
		if data.has("isRooted"): status_effects["rooted"] = bool(data.isRooted)
	
	if data.has("currentShipId") and not is_in_group("enemies"):
		var sid = int(data.currentShipId)
		if sid != current_ship_id:
			current_ship_id = sid
			# v210.160: Limpieza RADICAL de equipo al cambiar de nave para evitar polución visual
			_clear_all_equipment_visuals()
			_setup_ship_visuals()
		
	# v210.131: Sincronía de Equipamiento Visual (Reflejar en el sprite/HUD)
	# Solo para entidades remotas: el equipo del jugador local se actualiza por inventory_data
	if data.has("equipped") and not is_in_group("player"):
		var new_eq = data.equipped
		if typeof(new_eq) == TYPE_DICTIONARY:
			if self.has_method("set"):
				self.set("equipped", new_eq.duplicate(true))
			
			if self.has_method("_recalculate_stats"):
				self.call("_recalculate_stats")

	# v3.5: Sincronía de Invisibilidad (STEALTH)
	if data.has("isInvisible") or data.has("isCamouflaged"):
		var inv = bool(data.get("isInvisible", false))
		var camo = bool(data.get("isCamouflaged", false))
		_update_invisibility_visuals(inv, camo)

	# v400.60: Sincronía de Zambullida (BURROW) - el enemigo se oculta bajo tierra
	if data.has("isBurrowed"):
		var buried = bool(data.get("isBurrowed", false))
		if buried != is_burrowed:
			is_burrowed = buried
			_update_burrow_visuals(buried)

	if data.has("inCombat"):
		server_in_combat = bool(data.get("inCombat", false))

	if not is_local:
		if current_shield > max_shield: max_shield = current_shield
		if current_hp > max_hp: max_hp = current_hp
	
	# v166.75: Capado de Seguridad (No exceder máximos sincronizados)
	current_hp = min(current_hp, max_hp)
	current_shield = min(current_shield, max_shield)
	
	var new_total = current_hp + current_shield
	var damage_taken = old_total - new_total
	var dying_now: bool = (data.has("isDead") and bool(data.isDead)) or (current_hp <= 0.0)
	
	var suppress_popup = is_first_enemy_sync or is_first_remote_sync or bool(data.get("suppressDamagePopup", false))

	# Popups de daño por Debuffs (Veneno: Verde, Hemorragia: Rojo Sangre)
	if data.has("debuffDamage"):
		var debuff_dmg = roundi(float(data.debuffDamage))
		if debuff_dmg > 0 and (not is_in_group("player") or Time.get_ticks_msec() - _last_debuff_popup_time > 300):
			_last_debuff_popup_time = Time.get_ticks_msec()
			var dtype = str(data.get("debuffType", ""))
			var is_p = dtype == "poison" or (dtype == "" and (status_effects.get("poisoned", false) or debuffs.has("poison") or poison_timer > 0.0))
			var clr = Color(0.4, 0.95, 0.4) if is_p else Color(0.95, 0.25, 0.25)
			_spawn_damage_text(str(debuff_dmg), clr)
		suppress_popup = true

	# Mostrar SIEMPRE el daño real completo (data.damage) aunque exceda la vida restante o oneshotee al objetivo
	if not suppress_popup:
		var raw_srv_dmg: float = float(data.get("damage", 0.0)) if data.has("damage") else 0.0
		var local_hit_recent: bool = (Time.get_ticks_msec() - _last_local_hit_ms) < 220
		var bullet_tag: String = str(data.get("bulletId", ""))
		var is_srv_explicit: bool = bullet_tag.begins_with("basic") or bullet_tag.begins_with("sphere") or bullet_tag.begins_with("ult") or bullet_tag.begins_with("combo")
		if raw_srv_dmg > 0.0 and (not local_hit_recent or is_srv_explicit):
			var show_dmg: int = roundi(raw_srv_dmg)
			var is_crit_dmg: bool = bool(data.get("isCrit", false))
			var dmg_txt: String = (str(show_dmg) + "!") if is_crit_dmg else str(show_dmg)
			var dmg_clr: Color = Color(1.0, 0.85, 0.25) if is_crit_dmg else Color.RED
			_spawn_damage_text(dmg_txt, dmg_clr)
			if not local_hit_recent and not bullet_tag.begins_with("basic") and AudioManager and AudioManager.has_method("play_impact_sound"):
				var srv_imp_kind: String = "crit" if is_crit_dmg else ("shield" if old_shield > 0.0 else "hull")
				AudioManager.play_impact_sound(srv_imp_kind, global_position, not is_in_group("player"))
		elif damage_taken >= max(10.0, max_hp * 0.05) and old_total > 0 and (not local_hit_recent or dying_now):
			_spawn_damage_text(str(int(damage_taken)), Color.RED)

	# v186.16: Sincronía de Resurrección Crítica (evaluar muerte DESPUÉS de emitir el popup de daño)
	if data.has("isDead"):
		var dead_on_server = bool(data.isDead)
		if is_dead and not dead_on_server:
			_resurrect(data)
		elif not is_dead and dead_on_server:
			# v_fix_dead: El jugador LOCAL no muere por señal de red — solo entidades remotas/enemigos.
			if not is_in_group("player"):
				die(is_first_remote_sync)
	elif data.has("hp") and current_hp > 0 and is_dead:
		_resurrect(data)
	elif current_hp <= 0 and not is_dead:
		if not is_in_group("player") and _has_synced_stats:
			die(is_first_remote_sync)
	
	# v400.15: Detección y visualización de Curación local (Vida en verde, Escudo en celeste) para TODOS
	var dh_int = roundi(current_hp) - roundi(old_hp)
	var ds_int = roundi(current_shield) - roundi(old_shield)
	
	if not is_first_enemy_sync and not is_first_remote_sync and not bool(data.get("suppressHealPopup", false)):
		var h_val = 0
		if data.has("healPopup"):
			h_val = roundi(float(data.healPopup))
		elif is_in_group("enemies") and data.has("amount") and float(data.get("amount", 0.0)) > 0.0:
			h_val = roundi(float(data.amount))
			
		if h_val > 0 or (data.has("healPopup") and bool(data.get("showZeroHealPopup", false))):
			_spawn_damage_text("+" + str(h_val), Color.GREEN)
		elif not data.has("healPopup") and not is_in_group("enemies"):
			if dh_int > 0 and old_hp > 0.0:
				_spawn_damage_text("+" + str(dh_int), Color.GREEN)
			
	if not is_first_enemy_sync and not is_first_remote_sync and ds_int > 0 and not (from_movement and is_in_group("enemies")) and not bool(data.get("suppressShieldPopup", false)):
		_spawn_damage_text("+" + str(ds_int), Color(0.0, 0.9, 0.9)) # Celeste / Cian
		
	if data.has("spheres"):
		var sm = get_node_or_null("SpheresManager")
		if is_instance_valid(sm):
			var sps = data.spheres
			if typeof(sps) == TYPE_ARRAY:
				for i in range(min(sps.size(), 4)):
					var s_data = sps[i]
					var new_skill = s_data.get("equipped") if s_data else null
					# v760.0: Comparar también la esfera física instalada
					var new_sphere = s_data.get("sphere") if s_data else null
					var cur_sphere = sm.spheres_data[i].get("sphere")
					var sphere_changed = false
					var n_sid = str(new_sphere.get("instanceId", new_sphere.get("id", ""))) if typeof(new_sphere) == TYPE_DICTIONARY else ""
					var c_sid = str(cur_sphere.get("instanceId", cur_sphere.get("id", ""))) if typeof(cur_sphere) == TYPE_DICTIONARY else ""
					if n_sid != c_sid: sphere_changed = true
					
					# Evitar spam de recarga si el slot no cambió
					var current = sm.spheres_data[i]["equipped"]
					var needs_update = sphere_changed
					
					if new_skill == null and current != null: needs_update = true
					elif new_skill != null and current == null: needs_update = true
					elif new_skill != null and current != null:
						var n_name = new_skill.get("skill_name", "") if typeof(new_skill) == TYPE_DICTIONARY else new_skill.get("skill_name")
						var c_name = current.skill_name
						if n_name != c_name: needs_update = true
						
					if needs_update:
						# v760.0: Pasar el slot completo para sincronizar esfera instalada + skill
						sm.equip_item(i, s_data)
		
	if data.has("isRage") or data.has("isRyze"):
		is_rage = bool(data.get("isRage", data.get("isRyze", false)))
		
	if data.has("type") and is_in_group("enemies"):
		var raw_type = str(data.get("type", entity_type))
		if raw_type != raw_entity_type:
			raw_entity_type = raw_type
		var t = int(raw_type)
		if t != entity_type or not is_instance_valid(_3d_model): 
			entity_type = t
			# Forzar recarga del modelo 3D al cambiar de tipo
			if is_instance_valid(_3d_model):
				_3d_model.queue_free()
				_3d_model = null
			if has_method("_setup_enemy_visuals"):
				call("_setup_enemy_visuals")
			
	# Forzar regenerar el tag para enemigos si estamos en local y somos T1/T4 etc
	_update_tags()

func _force_update_tags():
	_last_rendered_username = ""
	_last_rendered_clan_tag = "__FORCE__"
	_last_rendered_party_role = "__FORCE__"
	_update_tags()

func _force_update_spheres():
	# Forzar redraw para que _proces recalcule la visibilidad de esferas
	# basada en la nueva configuración de SettingsManager.show_own_spheres / show_other_spheres
	queue_redraw()

func _should_show_name_tag() -> bool:
	if is_in_group("enemies"):
		return SettingsManager.show_enemy_tags
	if is_in_group("player"):
		if not SettingsManager.show_player_tags:
			return false
		# v1.56: El jugador local debe ver su propio rol de party aunque tenga
		# oculto su nombre propio (show_own_name_tag = false).
		if SettingsManager.show_own_name_tag:
			return true
		return _get_party_role() != ""
	return SettingsManager.show_player_tags

func _get_party_role() -> String:
	if is_in_group("enemies"):
		return ""
	var pm = get_node_or_null("/root/PartyManager")
	if not pm or not pm.current_party:
		return ""
	var role = ""
	if db_id != "":
		role = pm.get_member_role(db_id)
	if role == "" and entity_id != "":
		role = pm.get_member_role(entity_id)
	if role == "" and username != "":
		role = pm.get_member_role(username)
	return role

func _update_tags():
	if not name_tag: return
	if get_meta("is_pooled", false):
		if is_instance_valid(name_tag): name_tag.visible = false
		return
	
	var is_enemy = is_in_group("enemies")
	var show_tag = _should_show_name_tag()
	var allow_tag_vis = show_tag and visible and not is_dead and not get_meta("is_pooled", false)
	if is_enemy and (current_hp <= 0.0 or username == "" or username == "Unknown"):
		allow_tag_vis = false
	
	# Obtener rol de party si es un jugador aliado/party
	var party_role = ""
	if not is_enemy:
		party_role = _get_party_role()

	# Verificar si los valores de identificación cambiaron para evitar reconstruir innecesariamente
	if (
		username == _last_rendered_username and
		clan_tag == _last_rendered_clan_tag and
		is_rage == _last_rendered_is_rage and
		pvp_status == _last_rendered_pvp_status and
		party_role == _last_rendered_party_role and
		_execution_marker_active == _execution_marker_last
	):
		if is_instance_valid(name_tag):
			name_tag.visible = allow_tag_vis
		return

	# Guardar valores actuales
	_last_rendered_hp = current_hp
	_last_rendered_shield = current_shield
	_last_rendered_max_hp = max_hp
	_last_rendered_max_shield = max_shield
	_last_rendered_username = username
	_last_rendered_clan_tag = clan_tag
	_last_rendered_is_rage = is_rage
	_last_rendered_pvp_status = pvp_status
	_last_rendered_party_role = party_role
	_execution_marker_last = _execution_marker_active

	if not name_tag is RichTextLabel:
		var rtl = RichTextLabel.new()
		rtl.name = name_tag.name
		rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rtl.bbcode_enabled = true
		rtl.scroll_active = false
		rtl.clip_contents = false
		rtl.fit_content = true
		rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
		
		var parent = name_tag.get_parent()
		if parent:
			parent.add_child(rtl)
			rtl.anchor_left = 0.0
			rtl.anchor_top = 0.0
			rtl.anchor_right = 0.0
			rtl.anchor_bottom = 0.0
			rtl.grow_horizontal = Control.GROW_DIRECTION_BOTH
			rtl.grow_vertical = Control.GROW_DIRECTION_BOTH
			name_tag.queue_free()
			name_tag = rtl
			
	if name_tag:
		var name_sz = SettingsManager.font_size_enemy_name if is_enemy else SettingsManager.font_size_player_name
		var name_bold = SettingsManager.bold_enemy_name if is_enemy else SettingsManager.bold_player_name
		
		name_tag.add_theme_font_size_override("normal_font_size", name_sz)
		name_tag.add_theme_font_size_override("bold_font_size", name_sz)
		name_tag.add_theme_font_size_override("font_size", name_sz)
		name_tag.add_theme_color_override("font_outline_color", Color.BLACK)
		name_tag.add_theme_constant_override("outline_size", 4)
		if name_tag is RichTextLabel:
			name_tag.bbcode_enabled = true
			var n_color = "#bf00ff" if is_rage else ("#ff3333" if pvp_status else "#ffffff")
			var txt = "[center]"

			var role_icon_str = ""
			if party_role != "":
				match party_role:
					"tank": role_icon_str = "🛡️"
					"healer": role_icon_str = "💚"
					"buffer": role_icon_str = "⚡"
					"dps": role_icon_str = "⚔️"
			
			if role_icon_str != "":
				var icon_sz = roundi(name_sz * 1.5)
				txt += "[font_size=" + str(icon_sz) + "]" + role_icon_str + "[/font_size]\n"

			if _execution_marker_active:
				var skull_sz = roundi(name_sz * 1.8)
				txt += "[font_size=" + str(skull_sz) + "][color=#ff2222]💀[/color][/font_size]\n"
			
			# Mostrar TAG de Flota con color según relación
			var name_str = username
			if clan_tag != "":
				var local_player = _get_player_node()
				var my_tag = ""
				if is_instance_valid(local_player) and "clan_tag" in local_player:
					my_tag = local_player.clan_tag.strip_edges()
				
				var tag_color = "#ffff00" # Amarillo = neutral/desconocido
				if my_tag != "" and my_tag.to_lower() == clan_tag.strip_edges().to_lower():
					tag_color = "#00ff44" # Verde = aliado (mismo clan)
				
				var wrap_b_start = "[b]" if name_bold else ""
				var wrap_b_end = "[/b]" if name_bold else ""
				name_str = wrap_b_start + "[color=" + tag_color + "][" + clan_tag + "][/color]" + wrap_b_end + " " + username
			
			# v1.56: Si es el jugador local y ocultó su propio nombre, mostrar
			# únicamente el ícono del rol de party (sin nick ni tag de flota).
			var show_identity = show_tag and (not is_in_group("player") or SettingsManager.show_own_name_tag)
			if show_identity:
				var wrap_name_start = "[b]" if name_bold else ""
				var wrap_name_end = "[/b]" if name_bold else ""
				if is_rage: txt += wrap_name_start + "[wave amp=50 freq=2][color=" + n_color + "]" + name_str + "[/color][/wave]" + wrap_name_end
				else: txt += wrap_name_start + "[color=" + n_color + "]" + name_str + "[/color]" + wrap_name_end
			
			txt += "[/center]"
			
			name_tag.text = txt
			name_tag.visible = allow_tag_vis
		else: 
			# Caso Label normal: sin BBCode, color plano
			var name_str = username
			if clan_tag != "": name_str = "[" + clan_tag + "] " + username
			var role_icon_str = ""
			if party_role != "":
				match party_role:
					"tank": role_icon_str = "🛡️"
					"healer": role_icon_str = "💚"
					"buffer": role_icon_str = "⚡"
					"dps": role_icon_str = "⚔️"
			if role_icon_str != "":
				name_str = role_icon_str + "\n" + name_str
			var show_identity = show_tag and (not is_in_group("player") or SettingsManager.show_own_name_tag)
			if show_identity:
				name_tag.text = name_str
			elif show_tag:
				name_tag.text = role_icon_str
			else:
				name_tag.text = ""
			name_tag.visible = allow_tag_vis
			if name_bold:
				name_tag.add_theme_font_override("font", SettingsManager.get_bold_font())
			else:
				name_tag.remove_theme_font_override("font")
				
			if is_rage:
				name_tag.add_theme_color_override("font_outline_color", Color(0.75, 0, 1))
				name_tag.add_theme_constant_override("outline_size", 10)
			else:
				name_tag.add_theme_color_override("font_outline_color", Color.BLACK)
				name_tag.add_theme_constant_override("outline_size", 4)

func set_execution_marker(active: bool) -> void:
	_execution_marker_active = active
	_update_tags()

func has_debuff(debuff_type: String) -> bool:
	return debuffs.has(debuff_type)

func get_debuffs_snapshot() -> Array:
	var snapshot = []
	for key in debuffs:
		var d = debuffs[key]
		d["type"] = key
		snapshot.append(d.duplicate())
	return snapshot

func set_debuff_timer(debuff_type: String, time_left: float, stacks: int = 1):
	if time_left <= 0:
		if debuffs.has(debuff_type):
			debuffs.erase(debuff_type)
			debuffs_updated.emit()
		return
	if debuffs.has(debuff_type):
		var prev = debuffs[debuff_type]
		var current_total = prev.get("total", time_left)
		if time_left > current_total:
			current_total = time_left
		debuffs[debuff_type] = {
			"time_left": time_left,
			"total": current_total,
			"stacks": stacks
		}
	else:
		debuffs[debuff_type] = {
			"time_left": time_left,
			"total": time_left,
			"stacks": stacks
		}
	debuffs_updated.emit()

var _debuff_cooldown: Dictionary = {}

func _refresh_debuffs_from_status_effects(status_timers: Dictionary = {}):
	if is_in_group("player"):
		return
	var changed = false
	var now = Time.get_ticks_msec()
	for se_key in DEBUFF_MAP:
		var info = DEBUFF_MAP[se_key]
		var is_active = status_effects.get(se_key, false)
		var has_srv_timer = status_timers.has(info.type) and float(status_timers[info.type]) > 0.0
		if is_active:
			if has_srv_timer:
				var srv_sec: float = float(status_timers[info.type]) / 1000.0
				if not debuffs.has(info.type):
					debuffs[info.type] = {"time_left": srv_sec, "total": srv_sec, "stacks": 1}
					changed = true
				else:
					var cur_left: float = float(debuffs[info.type].get("time_left", 0.0))
					var cur_tot: float = float(debuffs[info.type].get("total", srv_sec))
					if srv_sec > cur_left + 0.15 or absf(srv_sec - cur_left) > 0.45:
						debuffs[info.type]["time_left"] = srv_sec
						if srv_sec > cur_tot:
							debuffs[info.type]["total"] = srv_sec
						changed = true
			elif not debuffs.has(info.type):
				if _debuff_cooldown.get(info.type, 0) > now - 1000:
					continue
				var duration = 3.0
				if info.type == "poly":
					if NetworkManager and NetworkManager.server_config and NetworkManager.server_config.has("enemyModels"):
						var em = NetworkManager.server_config["enemyModels"]
						for e_id in em:
							var cfg = em[e_id]
							if cfg.has("mechanics") and typeof(cfg["mechanics"]) == TYPE_ARRAY:
								for mech in cfg["mechanics"]:
									if mech.get("type") == "polymorph" and mech.has("polyDuration"):
										duration = float(mech["polyDuration"]) / 1000.0
										break
				debuffs[info.type] = {"time_left": duration, "total": duration, "stacks": 1}
				changed = true
		else:
			if info.type == "vulnerable" and vulnerability_timer > 0.0:
				continue
			if debuffs.has(info.type):
				debuffs.erase(info.type)
				_debuff_cooldown[info.type] = now
				changed = true
	if changed:
		debuffs_updated.emit()

func _force_clear_poly_visual() -> void:
	# v410.3: Limpieza inmediata y forzada de todos los efectos visuales de polimorfia
	# Se llama cuando playerStatSync notifica que poly terminó (sin esperar al _process)
	if is_instance_valid(_3d_model):
		var poly_cube = _3d_model.get_node_or_null("PolymorphCube")
		if is_instance_valid(poly_cube):
			poly_cube.queue_free()
		# Restaurar visibilidad de todos los hijos del modelo 3D
		for child in _3d_model.get_children():
			if child.name != "PolymorphCube":
				child.visible = true
		# Eliminar cualquier material override azul del modelo 3D
		_apply_material_recursive(_3d_model, null, false)
	# Restaurar sprite 2D al color original solo si no hay debuffs activos
	if is_instance_valid(sprite) and not _has_any_status_color():
		sprite.modulate = Color.WHITE

func _has_any_status_color() -> bool:
	var is_poison = poison_timer > 0.0 or debuffs.has("poison") or status_effects.get("poisoned", false)
	var is_bleed = bleed_timer > 0.0 or debuffs.has("bleed") or status_effects.get("bleeding", false)
	var is_slow = (has_method("get") and get("slow_points") != null and float(get("slow_points")) > 1.0) or slow_timer > 0.0 or debuffs.has("slow") or status_effects.get("slowed", false)
	var is_cc = status_effects.get("stunned", false) or status_effects.get("frozen", false) or status_effects.get("feared", false) or debuffs.has("stun") or debuffs.has("freeze") or debuffs.has("fear")
	return is_poison or is_bleed or is_slow or is_cc

func _on_status_effects_sync(_data: Dictionary):
	pass # Override en Player.gd

func _resurrect(data: Dictionary):
	# v306.5: Lógica de Resurrección Centralizada (Soluciona Invisibilidad por Culling)
	_clear_temp_speed_buffs()
	is_dead = false
	is_teleporting = true 
	_clear_wreckage_marker()

	# 1. Salto instantáneo a la posición de respawn
	if data.has("x") and data.has("y"):
		global_position = Vector2(_safe_float(data.x, global_position.x), _safe_float(data.y, global_position.y))
		target_position = global_position
		if data.has("rot"):
			rotation = _safe_float(data.rot, rotation)
			target_rotation = rotation

	# 2. Reset visual completo (Igual que el Player al spawnear)
	# v416.1: Desmarcar pooling ANTES de rebuild para que se reconstruya el
	# body 3D si el marcador de muerte ya lo había liberado
	set_meta("is_pooled", false)
	_update_flash_visuals(0.0)
	rebuild_3d_layout()
	
	# Limpiar auras activas viejas del pooling
	for mId in active_auras:
		var aura_data = active_auras[mId]
		if aura_data.has("node_3d") and is_instance_valid(aura_data.node_3d):
			aura_data.node_3d.queue_free()
		if aura_data.has("particles_3d") and is_instance_valid(aura_data.particles_3d):
			aura_data.particles_3d.queue_free()
	active_auras.clear()

	# 3. Restaurar visibilidad y estado de todos los componentes
	modulate = Color(1, 1, 1, 1)
	visible = true; show()
	if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = true
	if is_instance_valid(world_root_3d): 
		world_root_3d.visible = true
		world_root_3d.scale = Vector3(1,1,1) # Reset de escala por si el pooling la rompió
	# v416.1: Reactivar TODAS las formas de colisión 2D al revivir
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", false)

	# 4. Reactivar procesos
	set_physics_process(true); set_process(true)

	# 5. Desbloquear culling y lerp de inmediato para evitar efecto acordeón
	is_teleporting = false
	
	if _ui_wrapper: _ui_wrapper.queue_redraw()

func take_damage(amt: float, attacker_pos: Vector2 = Vector2.ZERO, attacker_id: String = "", ammo_type: String = ""):
	if is_in_strange_dimension or in_strange_dimension: return
	# v400.10: Control de PvP y modo combate en mapas tranquilos
	var target_is_player = is_in_group("player") or is_in_group("remote_players")
	if target_is_player and attacker_id != "":
		var attacker_node = null
		var attacker_is_player = false
		for ent in get_tree().get_nodes_in_group("entities"):
			if str(ent.get("entity_id")) == attacker_id:
				attacker_node = ent
				if ent.is_in_group("player") or ent.is_in_group("remote_players"):
					attacker_is_player = true
				break
				
		if attacker_is_player:
			# v690.3: Evitar predicción de daño entre aliados (party/clan)
			var is_same_clan = false
			if clan_tag != "" and is_instance_valid(attacker_node) and "clan_tag" in attacker_node and attacker_node.clan_tag != "":
				if clan_tag.strip_edges().to_lower() == attacker_node.clan_tag.strip_edges().to_lower():
					is_same_clan = true
			
			var is_same_party = false
			var pm = get_node_or_null("/root/PartyManager")
			if pm and pm.get("current_party") != null:
				# 1. Comparar nombres en minúsculas (insensible a mayúsculas/minúsculas)
				var party_names = pm.current_party.get("names", [])
				var party_names_lower = []
				for n in party_names:
					if typeof(n) == TYPE_STRING:
						party_names_lower.append(n.strip_edges().to_lower())
				
				var my_name_lower = username.strip_edges().to_lower()
				var attacker_name_lower = attacker_node.username.strip_edges().to_lower() if is_instance_valid(attacker_node) else ""
				
				if my_name_lower != "" and attacker_name_lower != "" and my_name_lower in party_names_lower and attacker_name_lower in party_names_lower:
					is_same_party = true
				
				# 2. Fallback: Comparar por DB IDs
				if not is_same_party and pm.current_party.has("members"):
					var party_members = pm.current_party.get("members", [])
					var my_db_id = db_id if "db_id" in self else ""
					var attacker_db_id = attacker_node.db_id if is_instance_valid(attacker_node) and "db_id" in attacker_node else ""
					if my_db_id != "" and attacker_db_id != "" and my_db_id in party_members and attacker_db_id in party_members:
						is_same_party = true
					
			if is_same_clan or is_same_party:
				return

			# Verificar si el mapa actual es zona PvP obligatoria
			var is_pvp_map = false
			var active_map = get_tree().get_first_node_in_group("map")
			if is_instance_valid(active_map):
				var raw_zone = active_map.zone_id
				var z_id_int = 1
				if typeof(raw_zone) == TYPE_STRING:
					if raw_zone.begins_with("dungeon"):
						z_id_int = 99
					elif raw_zone.begins_with("extract_"):
						var parts = raw_zone.split("_")
						if parts.size() > 1:
							z_id_int = int(parts[1])
						else:
							z_id_int = 10
					else:
						z_id_int = int(raw_zone)
				else:
					z_id_int = int(raw_zone)
				var z_str = str(z_id_int)
				if GameConstants.get("MAPS_CONFIG") and GameConstants.MAPS_CONFIG.has(z_str):
					var map_cfg = GameConstants.MAPS_CONFIG[z_str]
					var pvp_mode = map_cfg.get("pvpMode", "tranquila")
					if pvp_mode in ["mandatory", "full_drop", "partial_drop", "inferno"]:
						is_pvp_map = true
						
			if not is_pvp_map:
				var target_pvp = pvp_status
				var attacker_pvp = false
				if is_instance_valid(attacker_node) and "pvp_status" in attacker_node:
					attacker_pvp = attacker_node.pvp_status
					
				if not (target_pvp and attacker_pvp):
					# Si alguno de los dos no tiene activado el modo combate en zona tranquila, se muestra +0
					_spawn_damage_text("+0", Color(0.7, 0.7, 0.7))
					return

	var original_amt = amt
	# Mecánica de colores cooperativa (boss_colors)
	if has_meta("boss_color"):
		var req_color = get_meta("boss_color")
		var my_color = ""
		var pl = get_tree().get_first_node_in_group("player")
		if is_instance_valid(pl) and pl.has_meta("my_color"):
			my_color = pl.get_meta("my_color")
		if my_color != req_color:
			amt = 0.0

	if invulnerable_timer > 0 or is_invulnerable:
		amt = 0 # v269.185: Bloqueo visual total de daño (0 en rojo para feedback)
	
	# v268.820: Soporte visual AAA para Muro de Energía (Wall Dome)
	for mId in active_auras:
		var a_data = active_auras[mId]
		if a_data.get("type") == "wall_dome":
			var radius = a_data.get("radius", 300.0)
			var pl = get_tree().get_first_node_in_group("player")
			if is_instance_valid(pl):
				var dist = pl.global_position.distance_to(global_position)
				if dist > radius:
					amt = 0.0
	
	var was_reflected: bool = reflect_timer > 0
	# v235.20: REFLEJO TOTAL (Prioridad absoluta sobre invulnerabildiad)
	if was_reflected:
		var r_amt = int(amt * 0.8)
		if r_amt < 1: r_amt = 1
		
		# 1. VISUAL: Garantizar efecto
		var target_node = null
		if attacker_id != "":
			for ent in get_tree().get_nodes_in_group("entities"):
				if str(ent.get("entity_id")) == attacker_id:
					target_node = ent; break
		
		var visual_target = Vector2.ZERO
		if target_node and is_instance_valid(target_node):
			visual_target = target_node.global_position
		elif attacker_pos != Vector2.ZERO and attacker_pos.distance_squared_to(global_position) > 400.0:
			visual_target = attacker_pos
		elif attacker_pos != Vector2.ZERO:
			var from_bullet_dir = (global_position - attacker_pos).normalized()
			visual_target = global_position + (from_bullet_dir if from_bullet_dir.length_squared() > 0.001 else Vector2.UP) * 350.0
		else:
			visual_target = global_position + Vector2.UP * 350.0

		_trigger_reflect_visual(visual_target)

		# 2. DAÑO: Notificación Red (Obligatorio) + Aplicación Local (Si existe el nodo)
		if is_in_group("player") and attacker_id != "" and attacker_id != entity_id:
			# Siempre notificar al servidor
			if NetworkManager:
				if target_node and is_instance_valid(target_node) and target_node.is_in_group("remote_players"):
					NetworkManager.send_event("playerHitByPlayer", {"victimId": attacker_id, "damage": r_amt, "isReflect": true})
				else:
					# Por defecto PvE si no es un jugador remoto conocido
					NetworkManager.send_event("enemyHit", {"enemyId": attacker_id, "damage": r_amt, "isReflect": true})
				print("[REFLECT-OUT] Devolviendo (Reflejo): ", r_amt, " a ", attacker_id)
			
			# Aplicar localmente solo para feedback visual inmediato
			if target_node and is_instance_valid(target_node) and target_node.has_method("take_damage"):
				target_node.take_damage(r_amt, global_position, entity_id)


	if is_god or is_dead: return
	
	if original_amt <= 0.0:
		_spawn_damage_text("0", Color.RED)
		if AudioManager and AudioManager.has_method("play_impact_sound"):
			AudioManager.play_impact_sound("reflect" if was_reflected else "blocked", global_position, false)
		return
		
	reset_combat_timer() # Bloqueo local de regen
	
	# v903.3: Si la entidad está vulnerable (El Juicio del Coloso), reflejar el daño amplificado en pantalla
	var is_vuln_hit = false
	if vulnerability_timer > 0.0 and vulnerability_mult > 1.0 and amt > 0.0:
		amt = maxf(amt + 1.0, roundf(amt * vulnerability_mult))
		is_vuln_hit = true

	# v235.31: Daño Local (Visual) para TODOS (incluyendo player)
	_last_local_hit_ms = Time.get_ticks_msec()
	var absorbed_by_shield: bool = current_shield >= amt and amt > 0.0
	if current_shield >= amt: current_shield -= amt
	else:
		var d = amt - current_shield
		current_hp -= d; current_shield = 0

	if AudioManager and AudioManager.has_method("play_impact_sound"):
		var lp_ref = get_tree().get_first_node_in_group("player")
		var lp_eid: String = str(lp_ref.get("entity_id")) if is_instance_valid(lp_ref) else ""
		var local_involved: bool = is_in_group("player") or (lp_eid != "" and attacker_id == lp_eid)
		var hit_kind: String = "hull"
		if was_reflected:
			hit_kind = "reflect"
		elif amt <= 0.0:
			hit_kind = "blocked"
		elif is_vuln_hit:
			hit_kind = "crit"
		elif absorbed_by_shield:
			hit_kind = "shield"
		AudioManager.play_impact_sound(hit_kind, global_position, not local_involved, 0.0, ammo_type)

	if is_vuln_hit:
		_spawn_damage_text(str(roundi(amt)) + "!", Color(1.0, 0.86, 0.25))
	else:
		_spawn_damage_text(str(roundi(amt)), Color.RED)
	_trigger_hit_flash()
	_play_shield_hit_vfx()

	_update_tags()
	if is_in_group("player") and has_method("_emit_stats"):
		call("_emit_stats") # v164.72: Actualizar HUD local instantáneamente
	if current_hp <= 0: die()

func apply_vulnerability(duration_sec: float, mult: float) -> void:
	if duration_sec <= 0.0 or mult <= 1.0:
		return
	vulnerability_timer = maxf(vulnerability_timer, duration_sec)
	vulnerability_mult = maxf(vulnerability_mult, mult)
	status_effects["vulnerable"] = true
	set_debuff_timer("vulnerable", vulnerability_timer)
	var pct := roundi((vulnerability_mult - 1.0) * 100.0)
	_spawn_damage_text("💔 VULNERABLE +%d%%" % pct, Color(0.42, 0.92, 1.0))

	# Anillo 3D cian-dorado alrededor del jefe indicando vulnerabilidad activa
	if is_instance_valid(world_root_3d) and not is_instance_valid(_vuln_ring_3d):
		var ring := MeshInstance3D.new()
		ring.name = "VulnerabilityRing3D"
		var r_size := 1.85
		if is_instance_valid(_3d_model) and _3d_model.has_meta("model_aabb_size"):
			var aabb_sz: Vector3 = _3d_model.get_meta("model_aabb_size", Vector3.ZERO)
			var max_xz := maxf(aabb_sz.x * _3d_model.scale.x, aabb_sz.z * _3d_model.scale.z)
			if max_xz > 0.5:
				r_size = clampf(max_xz * 0.62, 1.4, 5.5)
		var tm := TorusMesh.new()
		tm.inner_radius = r_size * 0.88
		tm.outer_radius = r_size
		tm.rings = 32
		tm.ring_segments = 6
		ring.mesh = tm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.35, 0.90, 1.0, 0.85)
		mat.emission_enabled = true
		mat.emission = Color(0.35, 0.90, 1.0)
		mat.emission_energy_multiplier = 5.0
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		ring.material_override = mat
		ring.position = Vector3(0.0, 0.35, 0.0)
		world_root_3d.add_child(ring)
		_vuln_ring_3d = ring

func _clear_vulnerability_visual() -> void:
	if is_instance_valid(_vuln_ring_3d):
		_vuln_ring_3d.queue_free()
	_vuln_ring_3d = null

func _make_particle_billboard_mat(p_tex: Texture2D) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = p_tex
	return m

func _trigger_reflect_visual(p_dest: Vector2):
	# Anti-spam: bajo ráfagas continuas no sobrecargar instancias
	var now_ms = Time.get_ticks_msec()
	if now_ms - _last_reflect_vfx_ms < 65:
		return
	_last_reflect_vfx_ms = now_ms

	var current_map = _get_map_node()
	var is_single = get_meta("is_single_world", false)
	var has_3d = is_single and is_instance_valid(current_map) and is_instance_valid(current_map.get("sub_viewport"))

	# Vector 2D base
	var dir_to_target = (p_dest - global_position).normalized()
	if dir_to_target.length_squared() < 0.001:
		dir_to_target = Vector2.UP

	if has_3d:
		var sub_vp: SubViewport = current_map.get("sub_viewport")
		var sf: float = current_map.scale_factor if "scale_factor" in current_map else 0.02
		var cz: float = current_map.correction_z if "correction_z" in current_map else 1.41421356

		var y_pos: float = 0.5
		if is_instance_valid(world_root_3d):
			y_pos = maxf(world_root_3d.position.y, 0.3)
		elif is_instance_valid(_3d_model):
			y_pos = maxf(_3d_model.global_position.y, 0.3)

		var my_pos_3d = Vector3(global_position.x * sf, y_pos, global_position.y * sf * cz)
		var target_pos_3d = Vector3(p_dest.x * sf, y_pos, p_dest.y * sf * cz)

		# Vector hacia el atacante en el plano de combate
		var to_target = target_pos_3d - my_pos_3d
		to_target.y = 0.0
		var dist = to_target.length()
		var dir3d = to_target.normalized() if dist > 0.05 else Vector3(dir_to_target.x, 0.0, dir_to_target.y * cz).normalized()

		# Radio del domo del escudo
		var shield_r = 0.75
		if is_instance_valid(_active_shield_vfx):
			shield_r = maxf(absf(_active_shield_vfx.global_transform.basis.get_scale().x), 0.5)

		var impact_pos = my_pos_3d + dir3d * shield_r

		# 1. Reacción elástica en el shader del escudo demoníaco activo
		if is_instance_valid(_active_shield_vfx) and "sphere_size" in _active_shield_vfx:
			var tw_shield = _active_shield_vfx.create_tween()
			tw_shield.tween_property(_active_shield_vfx, "sphere_size", 0.16, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw_shield.tween_property(_active_shield_vfx, "sphere_size", 0.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

		# 2. Destello de impacto sobre la superficie del escudo con shader de Hit Demoníaco
		if VFXHitDemonScene:
			var hit_shield = VFXSystem.get_vfx_from_pool(VFXHitDemonScene)
			if is_instance_valid(hit_shield):
				sub_vp.add_child(hit_shield)
				hit_shield.position = impact_pos
				hit_shield.scale = Vector3(0.55, 0.55, 0.55)
				if hit_shield is GPUParticles3D:
					hit_shield.emitting = true
				var tw_hs = hit_shield.create_tween()
				tw_hs.tween_interval(0.5)
				tw_hs.tween_callback(func():
					if is_instance_valid(hit_shield):
						VFXSystem.recycle_vfx_to_pool(hit_shield)
				)

		# 3. Luz dinámica de deflexión en la superficie del escudo
		var defl_light = OmniLight3D.new()
		defl_light.light_color = Color(1.0, 0.25, 0.08)
		defl_light.light_energy = 3.8
		defl_light.omni_range = 4.5
		sub_vp.add_child(defl_light)
		defl_light.position = impact_pos
		var tw_dl = defl_light.create_tween()
		tw_dl.tween_property(defl_light, "light_energy", 0.0, 0.12)
		tw_dl.tween_callback(defl_light.queue_free)

		# 4. Chispas 3D esféricas de deflexión reflectiva (sin planos cortados)
		_ensure_entity_vfx_static_cache()
		var sparks = CPUParticles3D.new()
		sparks.amount = 14
		sparks.lifetime = 0.25
		sparks.one_shot = true
		sparks.explosiveness = 0.95
		sparks.direction = (dir3d + Vector3(0, 0.2, 0)).normalized()
		sparks.spread = 45.0
		sparks.gravity = Vector3(0, -5.0, 0)
		sparks.initial_velocity_min = 2.0
		sparks.initial_velocity_max = 4.5
		sparks.mesh = _reflect_spark_mesh
		sub_vp.add_child(sparks)
		sparks.position = impact_pos
		sparks.emitting = true
		var tw_sp = sparks.create_tween()
		tw_sp.tween_interval(0.3)
		tw_sp.tween_callback(sparks.queue_free)

		# 5. ASSET PROYECTIL DE REFLECT 3D (Devuelve el ataque al agresor con shaders de VFX)
		if VFXLaserProjectileScene:
			var reflect_proj = VFXSystem.get_vfx_from_pool(VFXLaserProjectileScene)
			if is_instance_valid(reflect_proj):
				sub_vp.add_child(reflect_proj)
				reflect_proj.position = impact_pos
				reflect_proj.scale = Vector3(0.65, 0.65, 0.65)

				# Orientar hacia la posición del atacante
				if impact_pos.distance_squared_to(target_pos_3d) > 0.001:
					reflect_proj.look_at(target_pos_3d, Vector3.UP)

				# Luz viva de proyectil en tránsito
				var p_light = OmniLight3D.new()
				p_light.light_color = Color(1.0, 0.28, 0.08)
				p_light.light_energy = 2.8
				p_light.omni_range = 4.0
				reflect_proj.add_child(p_light)

				# Velocidad de contraataque veloz
				var travel_time = clampf(dist / 38.0, 0.10, 0.28)

				var tw_proj = reflect_proj.create_tween()
				tw_proj.tween_property(reflect_proj, "position", target_pos_3d, travel_time).set_trans(Tween.TRANS_LINEAR)

				var on_proj_reach = func():
					if is_instance_valid(sub_vp):
						# Impacto detonante en el atacante con shaders de VFX
						var hit_scene = VFXLaserHitScene if VFXLaserHitScene else VFXHitDemonScene
						if hit_scene:
							var target_hit = VFXSystem.get_vfx_from_pool(hit_scene)
							if is_instance_valid(target_hit):
								sub_vp.add_child(target_hit)
								target_hit.position = target_pos_3d
								target_hit.scale = Vector3(0.75, 0.75, 0.75)
								if target_hit is GPUParticles3D:
									target_hit.emitting = true
								var tw_th = target_hit.create_tween()
								tw_th.tween_interval(0.55)
								tw_th.tween_callback(func():
									if is_instance_valid(target_hit):
										VFXSystem.recycle_vfx_to_pool(target_hit)
								)

						# Flash dinámico de impacto en el objetivo
						var targ_light = OmniLight3D.new()
						targ_light.light_color = Color(1.0, 0.35, 0.1)
						targ_light.light_energy = 3.5
						targ_light.omni_range = 5.0
						sub_vp.add_child(targ_light)
						targ_light.position = target_pos_3d
						var tw_tl = targ_light.create_tween()
						tw_tl.tween_property(targ_light, "light_energy", 0.0, 0.14)
						tw_tl.tween_callback(targ_light.queue_free)

					if is_instance_valid(reflect_proj):
						if is_instance_valid(p_light):
							p_light.queue_free()
						VFXSystem.recycle_vfx_to_pool(reflect_proj)

				tw_proj.tween_callback(on_proj_reach)
	else:
		# Fallback 2D sin lienzo 3D: haz estilizado sin sprites planos rotos
		var layer := _blink_vfx_layer()
		if layer != null:
			var beam := Line2D.new()
			beam.width = 4.0
			beam.default_color = Color(3.0, 0.5, 0.1, 1.0)
			beam.add_point(global_position)
			beam.add_point(global_position + dir_to_target * 120.0)
			layer.add_child(beam)
			var tw_b = beam.create_tween()
			tw_b.tween_property(beam, "modulate:a", 0.0, 0.15)
			tw_b.tween_callback(beam.queue_free)

	print("[REFLECT VFX 3D] Reflejando proyectil hacia: ", p_dest)

func _play_shield_hit_vfx():
	if _active_shield_type == "" or not is_instance_valid(_active_shield_vfx): return
	var hit_scene = null
	match _active_shield_type:
		"shield": hit_scene = VFXHitHexScene
		"reflect": hit_scene = VFXHitDemonScene
		"heal": hit_scene = VFXHitGreenScene
		"invulnerable": hit_scene = VFXHitYellowScene
	if hit_scene and is_instance_valid(_3d_model):
		var hit_vfx = VFXSystem.get_vfx_from_pool(hit_scene)
		if is_instance_valid(hit_vfx):
			_3d_model.add_child(hit_vfx)
			hit_vfx.scale = Vector3(0.65, 0.65, 0.65)
			if hit_vfx is GPUParticles3D:
				hit_vfx.emitting = true
			var tw_vfx = hit_vfx.create_tween()
			var life_d = hit_vfx.lifetime if "lifetime" in hit_vfx else 0.4
			tw_vfx.tween_interval(life_d + 0.1)
			tw_vfx.tween_callback(func():
				if is_instance_valid(hit_vfx):
					VFXSystem.recycle_vfx_to_pool(hit_vfx)
			)

func _get_combat_text_3d_pos() -> Vector3:
	if not is_instance_valid(world_root_3d):
		return Vector3.ZERO
	if is_in_group("enemies"):
		var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
		var can_float_check = bool(enemy_cfg.get("canFloat", true))
		if not can_float_check:
			# Modelos terrestres tienen los pies en world_root_3d.global_position; subimos al centro del torso
			var body_h := 2.4 if entity_type < 101 else 5.0
			if is_instance_valid(_3d_model) and _3d_model.has_meta("model_aabb_size"):
				var aabb_sz: Vector3 = _3d_model.get_meta("model_aabb_size", Vector3.ZERO)
				if aabb_sz.y > 0.0:
					body_h = aabb_sz.y * _3d_model.scale.y
			elif enemy_cfg.has("hudHeight"):
				body_h = float(enemy_cfg.get("hudHeight", body_h))
			return world_root_3d.global_position + Vector3(0, body_h * 0.5, 0)
	return world_root_3d.global_position

func _sync_combat_text_layer(p_force_project: bool = false) -> void:
	if not is_instance_valid(_combat_text_layer):
		return
	var is_single = get_meta("is_single_world", false)
	if is_single and is_instance_valid(world_root_3d):
		if p_force_project or _combat_text_layer.get_child_count() > 0:
			_combat_text_layer.global_position = _project_3d_pos_to_2d(_get_combat_text_3d_pos())
	else:
		_combat_text_layer.position = Vector2.ZERO
	_combat_text_layer.global_rotation = 0.0
	if is_instance_valid(_ui_wrapper):
		_combat_text_layer.visible = _ui_wrapper.visible
		_combat_text_layer.scale = _ui_wrapper.scale
		_combat_text_layer.modulate = _ui_wrapper.modulate

func _classify_combat_text(txt: String, side_badge: bool) -> String:
	if side_badge:
		return "badge"
	if txt.begins_with("+") and txt != "+0" and txt.substr(1).is_valid_int():
		return "heal"
	return "main"

func _get_world_damage_layer() -> Node2D:
	if not is_inside_tree():
		return null
	var w: Node = get_tree().get_first_node_in_group("world_node")
	if not is_instance_valid(w):
		return null
	var host: Node = w.get("entities_node") if is_instance_valid(w.get("entities_node")) else w
	var existing := host.get_node_or_null("WorldDamageTextLayer") as Node2D
	if is_instance_valid(existing):
		return existing
	var layer := Node2D.new()
	layer.name = "WorldDamageTextLayer"
	layer.z_index = 250
	host.add_child(layer)
	return layer

func _spawn_damage_text(txt: String, clr: Color, icon_tex: Texture2D = null, side_badge: bool = false, action_tag: String = "", stacks: int = 0, is_max: bool = false):
	var dt_script = DamageTextScript
	if not dt_script:
		return

	var use_body_origin := is_instance_valid(_combat_text_layer)
	var is_boss := entity_type >= 101 and not is_in_group("player") and not is_in_group("remote_players")
	var is_enemy_ent := is_in_group("enemies")
	var detach_to_world := is_enemy_ent or is_dead or current_hp <= 0.0
	var world_layer: Node2D = _get_world_damage_layer() if detach_to_world else null
	var use_world_layer := is_instance_valid(world_layer)
	var target_parent: Node = world_layer if use_world_layer else (_combat_text_layer if use_body_origin else (_ui_wrapper if is_instance_valid(_ui_wrapper) else self))

	var spawn_y := -6.0 if use_body_origin else -35.0
	if not use_body_origin:
		if is_instance_valid(name_tag) and name_tag.visible:
			spawn_y = minf(name_tag.position.y - 12.0, -35.0)
		elif is_instance_valid(_ui_wrapper):
			spawn_y = -35.0

	if use_body_origin:
		_sync_combat_text_layer(true)
	var origin_world: Vector2 = _combat_text_layer.global_position if use_body_origin else global_position
	var local_base: Vector2 = world_layer.to_local(origin_world) if use_world_layer else Vector2.ZERO

	var active_dts := []
	var recent_main := []
	var recent_badges := []
	var now_ms = Time.get_ticks_msec()
	var category := _classify_combat_text(txt, side_badge) if use_body_origin else ""
	var heal_val := txt.substr(1).to_int() if category == "heal" else 0

	for child in target_parent.get_children():
		if child.get_script() == dt_script and child.visible:
			if use_world_layer:
				if absf(child.position.x - local_base.x) > 120.0 or absf(child.position.y - (local_base.y + spawn_y)) > 65.0:
					continue
			# Evitar duplicar un badge de skill si acaba de aparecer hace <350ms para la misma textura
			if side_badge and icon_tex != null and child.get("is_side_badge") == true:
				if (now_ms - int(child.get("spawned_at_ms"))) < 350 and child.get("icon_rect") and child.icon_rect.texture == icon_tex:
					if child.label.text == "":
						if child.has_method("update_badge"):
							child.update_badge(txt, clr, stacks, is_max)
						return
					elif txt == "":
						return
			# Agrupar ticks rápidos de curación/escudo del mismo color para no saturar
			if category == "heal" and child.get("is_coalescable_heal") == true and (now_ms - int(child.get("spawned_at_ms"))) < 240:
				if child.label and child.label.modulate.is_equal_approx(clr) and child.has_method("accumulate_value"):
					child.accumulate_value(heal_val)
					return

			active_dts.append(child)
			var ref_y := (local_base.y + ((-10.0 if side_badge else spawn_y) if use_body_origin else spawn_y)) if use_world_layer else ((-10.0 if side_badge else spawn_y) if use_body_origin else spawn_y)
			if abs(child.position.y - ref_y) < 30.0:
				if child.get("is_side_badge") == true:
					recent_badges.append(child)
				else:
					recent_main.append(child)

	# Cap por entidad en batallas masivas (20v20): reciclar el popup más viejo si ya hay >= 12 visibles
	while active_dts.size() >= 12:
		var oldest = active_dts.pop_front()
		if is_instance_valid(oldest) and oldest.has_method("_recycle"):
			oldest._recycle()

	var dt = dt_script.acquire(dt_script)
	dt.z_index = 100
	dt.is_side_badge = side_badge
	dt.action_tag = action_tag

	var offset_x := 0.0
	if side_badge:
		var lanes = [78.0, -78.0, 118.0, -118.0] if (use_body_origin and is_boss) else [54.0, -54.0, 92.0, -92.0]
		var idx = recent_badges.size() % lanes.size()
		offset_x = lanes[idx]
		var badge_base_y := -10.0 if use_body_origin else spawn_y
		spawn_y = badge_base_y - 26.0 * floori(float(recent_badges.size()) / float(lanes.size()))
	else:
		# Centrado sobre la entidad; solo separa un poco si coinciden varios en el mismo instante
		var pair_sep := 24.0
		var triple_sep := 34.0
		if recent_main.size() == 1:
			recent_main[0].position.x = local_base.x - pair_sep
			offset_x = pair_sep
		elif recent_main.size() == 2:
			recent_main[0].position.x = local_base.x - triple_sep
			recent_main[1].position.x = local_base.x
			offset_x = triple_sep
		elif recent_main.size() >= 3:
			spawn_y -= 18.0 * float(recent_main.size() % 3)

	target_parent.add_child(dt)
	dt.position = local_base + Vector2(offset_x, spawn_y)

	if dt.has_method("setup"):
		dt.setup(txt, clr, icon_tex, stacks, is_max)

	if use_body_origin and dt.has_method("configure_motion"):
		if side_badge:
			dt.configure_motion(Vector2(0.0, -75.0), 1.15, 18, 0.0, 0.94, 0.90, 1.15)
		elif category == "heal":
			dt.is_coalescable_heal = true
			dt.numeric_prefix = "+"
			dt.numeric_accum = heal_val
			var heal_fsize := 20 if is_enemy_ent else 19
			dt.configure_motion(Vector2(0.0, -100.0), 0.98, heal_fsize, 0.0, 0.94, 0.90, 1.14)
		else:
			var is_big := txt.ends_with("!")
			var base_fs := 22 if is_enemy_ent else 20
			var big_fs := 25 if is_enemy_ent else 23
			var fsize := big_fs if is_big else base_fs
			var dur := 1.12 if is_big else 1.0
			var pk := 1.28 if is_big else 1.18
			dt.configure_motion(Vector2(0.0, -105.0), dur, fsize, 0.0, 0.94, 0.90, pk)

func die(silent_visuals: bool = false):
	if is_dead or get_meta("is_pooled", false): return
	is_dead = true
	current_hp = 0.0
	_display_hp = 0.0
	
	# 1. Detener toda la lógica del objeto inmediatamente
	set_physics_process(false)
	set_process(false)
	
	# 2. Desaparecer el asset al instante (Evita quedar congelado o en blanco)
	visible = false
	if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = false
	if is_instance_valid(_combat_text_layer): _combat_text_layer.visible = false
	if is_instance_valid(world_root_3d): world_root_3d.visible = false
	
	for jet in _3d_propulsion_jets:
		if is_instance_valid(jet):
			jet.stop_immediate()
	if is_instance_valid(_3d_propulsion):
		_3d_propulsion.emitting = false
	for p in _3d_propulsion_extra:
		if is_instance_valid(p):
			p.emitting = false
	if is_instance_valid(_prop_sparks):
		_prop_sparks.emitting = false
	for s in _prop_sparks_extra:
		if is_instance_valid(s):
			s.emitting = false
	_prop_ignition = 0.0
	if is_instance_valid(_prop_mesh_mat):
		_prop_mesh_mat.albedo_color.a = 0.0
	if is_instance_valid(_prop_spark_mat):
		_prop_spark_mat.albedo_color.a = 0.0
	
	ult_phantom_timer = 0.0
	if is_instance_valid(_ult_phantom_vfx):
		if _ult_phantom_vfx.has_method("stop_and_fade"):
			_ult_phantom_vfx.stop_and_fade(0.15)
	ult_overclock_timer = 0.0
	if is_instance_valid(_ult_overclock_vfx):
		if _ult_overclock_vfx.has_method("stop_and_fade"):
			_ult_overclock_vfx.stop_and_fade(0.15)
	_clear_taunt_link_vfx()
	if has_method("_clear_cast_visual"):
		call("_clear_cast_visual")
	# Limpieza explícita de esferas 3D en muerte para evitar que queden flotando y agrandadas
	for s in _3d_spheres:
		if is_instance_valid(s):
			s.queue_free()
	_3d_spheres = [null, null, null, null]
	
	# 3. Limpieza de efectos visuales residuales para el pooling/respawn
	_update_flash_visuals(0.0)
	if is_instance_valid(sprite):
		sprite.modulate = Color(1, 1, 1, 1)
		
	# Limpiar auras visuales activas en muerte
	for mId in active_auras:
		var aura_data = active_auras[mId]
		if aura_data.has("node_3d") and is_instance_valid(aura_data.node_3d):
			aura_data.node_3d.queue_free()
		if aura_data.has("particles_3d") and is_instance_valid(aura_data.particles_3d):
			aura_data.particles_3d.queue_free()
	active_auras.clear()
	
	# Limpiar marcador de Choque Devastador en muerte
	if has_meta("choque_marker_3d"):
		var ch_marker = get_meta("choque_marker_3d")
		if is_instance_valid(ch_marker): ch_marker.queue_free()
		remove_meta("choque_marker_3d")
		
	# 4. Spawnear la explosión (VFX) justo donde estaba la nave (omitir si entró al AOI ya caído)
	if not silent_visuals:
		_spawn_death_vfx()

	var is_special_defense = entity_type == 200 or entity_type == 201 or "pillar" in entity_id or "orb" in entity_id
	if not silent_visuals and not is_in_group("player") and not is_in_group("remote_players") and not is_special_defense:
		if AudioManager and AudioManager.has_method("play_enemy_death_sound"):
			var is_boss_ent: bool = (entity_type >= 101 and entity_type < 200) or (has_meta("is_boss") and get_meta("is_boss") == true) or (get("is_boss") == true)
			AudioManager.play_enemy_death_sound(global_position, is_boss_ent)

	# Spawnear el marcador de restos (evitar para pilares y orbes de agua)
	if not is_special_defense:
		_spawn_wreckage_marker()
	
	# v416.1: Desactivar TODAS las formas de colisión 2D al morir. El CollisionPolygon2D
	# del escenario quedaba activo y seguía bloqueando el espacio aunque el body esté invisible
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", true)
	
	# 5. Lógica de pooling/limpieza para enemigos
	if not is_in_group("player") and not is_in_group("remote_players"): 
		if is_special_defense:
			ult_heal_buff_timer = 0.0
			_ult_heal_buff_particles = null
			_safe_free_world_root_3d()
			queue_free()
		else:
			ult_heal_buff_timer = 0.0
			_ult_heal_buff_particles = null
			_safe_free_world_root_3d()
			deactivate_for_pooling()

# ---------------------------------------------------------
# v266.985: Mecánicas de Ataque Orbital (Pedido del Usuario)
# Gestionadas por Projectile.gd y EntityMechanicsVFX.gd

# ==============================================================================
# MECÁNICAS DE ENEMIGOS Y AURAS (Delegadas en EntityMechanicsVFX)
# ==============================================================================
func _on_enemy_action(data):
	if _mechanics_vfx: _mechanics_vfx.handle_enemy_action(data)

func _stop_orbital_orbit():
	if _mechanics_vfx: _mechanics_vfx.stop_orbital_orbit()

func _fire_orbital_strike():
	if _mechanics_vfx: _mechanics_vfx.fire_orbital_strike()

func _on_enemy_aura(data):
	if _mechanics_vfx: _mechanics_vfx.handle_enemy_aura(data)

func _on_enemy_aura_tick(data):
	if str(data.get("id", "")) != entity_id: return
	if _mechanics_vfx: _mechanics_vfx.handle_enemy_aura_tick(data)

func _update_auras(delta):
	if _mechanics_vfx: _mechanics_vfx.update_auras(delta)

func _adjust_visuals(_type): 
	if is_in_group("enemies"):
		_setup_enemy_visuals()
		queue_redraw()

# v165.80: Sistema de Burbujas Apiladas (Frame Stacking) con contenedor adaptable desde la nave
func show_bubble(p_text: String):
	var use_body_origin := is_instance_valid(_combat_text_layer)
	var bubble_container = _combat_text_layer if use_body_origin else (_ui_wrapper if is_instance_valid(_ui_wrapper) else self)

	var bubble = Label.new()
	bubble.text = p_text
	bubble.set_meta("is_chat_bubble", true)
	bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bubble.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bubble.grow_horizontal = Control.GROW_DIRECTION_BOTH

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.7)
	style.border_width_left = 1; style.border_width_top = 1
	style.border_width_right = 1; style.border_width_bottom = 1
	style.border_color = Color(0, 1, 1, 0.8)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8; style.content_margin_right = 8
	style.content_margin_top = 4; style.content_margin_bottom = 4

	bubble.add_theme_stylebox_override("normal", style)
	var font_sz: int = SettingsManager.font_size_chat_bubble
	bubble.add_theme_font_size_override("font_size", font_sz)
	if SettingsManager.bold_chat_bubble:
		bubble.add_theme_font_override("font", SettingsManager.get_bold_font())
	bubble.add_theme_color_override("font_shadow_color", Color.BLACK)

	const MAX_BUBBLE_WIDTH := 280.0
	var padding_x: float = style.content_margin_left + style.content_margin_right
	bubble_container.add_child(bubble)

	var font_obj: Font = bubble.get_theme_font("font")
	var natural_text_w: float = font_obj.get_string_size(p_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x if font_obj else float(p_text.length() * font_sz)

	if natural_text_w + padding_x > MAX_BUBBLE_WIDTH:
		bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bubble.custom_minimum_size = Vector2(MAX_BUBBLE_WIDTH, 0)
	else:
		bubble.autowrap_mode = TextServer.AUTOWRAP_OFF
		bubble.custom_minimum_size = Vector2.ZERO

	bubble.reset_size()

	var bubble_w: float = maxf(bubble.size.x, bubble.get_combined_minimum_size().x)
	var bubble_h: float = maxf(bubble.size.y, bubble.get_combined_minimum_size().y)

	# Subir los mensajes anteriores usando el tamaño real de la nueva burbuja
	var stack_step: float = maxf(26.0, bubble_h + 6.0)
	for child in bubble_container.get_children():
		if child != bubble and child.has_meta("is_chat_bubble"):
			if child.has_meta("y_tween"):
				var prev_ytw: Tween = child.get_meta("y_tween")
				if is_instance_valid(prev_ytw):
					prev_ytw.kill()
			var base_target_y: float = float(child.get_meta("target_y", child.position.y))
			var next_target_y: float = base_target_y - stack_step
			child.set_meta("target_y", next_target_y)
			var shift_tw = create_tween().set_parallel(true)
			shift_tw.tween_property(child, "position:y", next_target_y, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			shift_tw.tween_property(child, "modulate:a", child.modulate.a * 0.75, 0.25)
			child.set_meta("y_tween", shift_tw)

	if use_body_origin:
		_sync_combat_text_layer(true)

	bubble.z_index = 10
	# Nace desde la nave (como los números de cura) y centrado dinámicamente al ancho real del texto
	var start_y := (-8.0 - bubble_h * 0.5) if use_body_origin else (-35.0 - bubble_h)
	var rest_y := start_y - 48.0
	bubble.position = Vector2(-bubble_w * 0.5, start_y)
	bubble.set_meta("target_y", rest_y)

	# Animación de subida desde la nave + autodestrucción segura
	var y_tw = create_tween()
	y_tw.tween_property(bubble, "position:y", rest_y, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	bubble.set_meta("y_tween", y_tw)

	var fade_tw = create_tween()
	fade_tw.tween_interval(4.0)
	fade_tw.tween_property(bubble, "modulate:a", 0.0, 1.0)
	fade_tw.finished.connect(bubble.queue_free)

func _setup_ship_visuals():
	# Limpieza de sprite anterior si existe para evitar duplicados
	if is_instance_valid(sprite): sprite.queue_free()
	if is_instance_valid(anim_player): anim_player.queue_free()
	
	var poly = get_node_or_null("Polygon2D")
	if poly: poly.visible = false
	
	sprite = Sprite2D.new(); sprite.name = "ShipSprite"
	
	# v210.50: SELECTOR DE ASSETS DINÁMICO
	var path = ""
	var h_f = 1; var v_f = 1
	var rot_offset = 0.0 # Compensación de rotación si el asset no apunta a la derecha
	
	# v222.0: ACTIVACIÓN DE FLOTA 3D (Mapeo dinámico y hardcoded tradicional)
	var glb_path = ""
	var ship_data = {}
	if GameConstants.SHIP_MODELS:
		for s in GameConstants.SHIP_MODELS:
			if int(s.get("id")) == int(current_ship_id):
				ship_data = s
				break

	if ship_data.has("assetPath") and ship_data.assetPath != "":
		glb_path = ship_data.assetPath
	else:
		match current_ship_id:
			1: glb_path = "res://assets/Personajes/3D/Nave1/futuristic+jet+3d+model_Clone1.glb"
			2: glb_path = "res://assets/Personajes/3D/Nave2/Nave2.glb"
			3: glb_path = "res://assets/Personajes/3D/Nave3/Nave3.glb"
			4: glb_path = "res://assets/Personajes/3D/Nave4/Nave4.glb"
			5: glb_path = "res://assets/Personajes/3D/Nave5/Nave5.glb"
			6: glb_path = "res://assets/Personajes/3D/Nave6/Nave6.glb"

	if glb_path != "" and ResourceLoader.exists(glb_path):
		_setup_3d_visuals(glb_path)
		
		# --- ROTACIÓN CONFIGURADA EN ADMINDASH (Sin rotaciones por defecto hardcodeadas) ---
		var actual_model = _3d_model.get_child(0) if _3d_model and _3d_model.get_child_count() > 0 else null
		if actual_model:
			var rx = float(ship_data.get("rotX", 0))
			var ry = float(ship_data.get("rotY", 0))
			var rz = float(ship_data.get("rotZ", 0))
			actual_model.rotation_degrees = Vector3(rx, ry, rz)
			
			# v220.72: APLICAR MEMORIA DE USUARIO (Si el piloto calibró esta nave en esta sesión)
			if _ship_rot_mem.has(current_ship_id):
				actual_model.rotation_degrees = _ship_rot_mem[current_ship_id]
			
			# Re-alinear el modelo con su rotación final
			_align_model_center(_3d_model, actual_model)
		_update_collision_size()
		return # Salto al modo 3D pro
	
	# Mapeo 2D original (Backup)
	match current_ship_id:
		1: path = "res://assets/Personajes/2D/Nave1/Nave1 (Lista).png"
		2: 
			path = "res://assets/Personajes/2D/Nave2/Nave2 (Lista).png"
			rot_offset = 90.0
		3: 
			path = "res://assets/Personajes/2D/Nave3/Nave3.png"
			rot_offset = 90.0
		4: 
			path = "res://assets/Personajes/2D/Nave4/Nave4.png"
			rot_offset = 90.0
		5: 
			path = "res://assets/Personajes/2D/Nave5/Nave5.png"
			rot_offset = 90.0
		6: 
			path = "res://assets/Personajes/2D/Nave6/Nave6.png"
			rot_offset = 90.0
		_:
			path = "res://assets/Personajes/2D/Nave1/Nave1 (Lista).png"
	
	if path == "": return
	
	var tex = load(path)
	if tex:
		sprite.texture = tex
		sprite.hframes = h_f
		sprite.vframes = v_f
		
		# v218.10: UNIFICACIÓN DE TAMAÑOS (Target 160x160 para todas las naves)
		var frame_w = tex.get_width() / float(h_f)
		var frame_h = tex.get_height() / float(v_f)
		var target_size = 160.0
		var s = target_size / max(frame_w, frame_h)
		sprite.scale = Vector2(s, s)
		
		# v210.55: COMPENSACIÓN DE ORIENTACIÓN (Si el asset no apunta a la derecha)
		if rot_offset != 0.0:
			sprite.rotation_degrees = rot_offset
		
		# Escalar Hitbox proporcionalmente
		var col = get_node_or_null("CollisionPolygon2D")
		if is_instance_valid(col): col.scale = Vector2((target_size * 0.85)/35.0, (target_size * 0.85)/35.0)
	
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(sprite)
	
	# v210.40: Configuración de AnimPlayer
	anim_player = AnimationPlayer.new()
	sprite.add_child(anim_player) 
	anim_player.root_node = NodePath(".")
	
	var lib = AnimationLibrary.new()
	anim_player.add_animation_library("", lib)
	
	# Mapeo de animaciones (Si son imágenes simples de 1 frame, h_f será 1)
	if h_f == 1:
		_create_anim(lib, "idle", 0, 1, 0.15, true)
		_create_anim(lib, "start_move", 0, 1, 0.08, false) 
		_create_anim(lib, "run", 0, 1, 0.1, true)      
		_create_anim(lib, "death", 0, 1, 0.08, false) 
	elif h_f == 4: # Caso especial Vulture
		_create_anim(lib, "idle", 0, 4, 0.15, true)
		_create_anim(lib, "start_move", 4, 4, 0.08, false) 
		_create_anim(lib, "run", 8, 4, 0.1, true)      
		_create_anim(lib, "death", 12, 4, 0.08, false) 
	
	anim_player.play("idle")

func _create_anim(lib: AnimationLibrary, a_name: String, start: int, count: int, step: float, loop: bool):
	var anim = Animation.new()
	var track = anim.add_track(Animation.TYPE_VALUE)
	# v210.41: Ruta absoluta al frame del nodo raíz del AnimationPlayer
	anim.track_set_path(track, NodePath(".:frame"))
	for i in range(count): anim.track_insert_key(track, i * step, start + i)
	if loop: anim.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation(a_name, anim)

func _setup_enemy_visuals():
	# Limpieza de modelos 3D y Viewports anteriores (evita heredar naves/sprites del pool)
	ult_heal_buff_timer = 0.0
	_ult_heal_buff_particles = null
	ult_phantom_timer = 0.0
	_ult_phantom_vfx = null
	ult_overclock_timer = 0.0
	_ult_overclock_vfx = null
	_safe_free_world_root_3d()
	_3d_model = null
	_3d_propulsion = null
	_3d_propulsion_extra = []
	_3d_propulsion_jets = []
	_prop_mesh_mat = null
	_prop_proc_mat = null
	_prop_sparks = null
	_prop_sparks_extra = []
	_prop_spark_mat = null
	_prop_color_tier = -1
	_prop_ignition = 0.0
	
	for c in get_children():
		if "Viewport" in c.name or c is Sprite2D or c is Polygon2D or c.name == "Ship3DRender" or c.name == "WaterOrbVisual" or (c is Line2D and c.name == "WaterOrbRing"):
			c.queue_free()

	if entity_type == 201:
		if is_instance_valid(name_tag): name_tag.visible = false
		if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = false
		_setup_water_orb_3d()
		return

	var glb_path = ""
	var enemy_rot_offset = 0.0
	var enemy_pitch_offset = 0.0 # v405: Inclinación sagital (eje Z local) para compensar poses agachadas de assets
	
	# Si el enemigo tiene una entrada en GameConstants.ENEMY_MODELS (sincronizado desde el
	# backend), extraemos la escala personalizada
	
	# Usar raw_entity_type primero (para "6-C"), si no, usar entity_type (para "6")
	var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
	var _model_scale = float(enemy_cfg.get("modelScale", 1.0))
	var _enemy_scale = 3.0 
	var path = "" 
	
	# v420.0: CONFIGURACIÓN DATA-DRIVEN (Manual de Activos)
	# Si el enemigo tiene una entrada en GameConstants.ENEMY_MODELS (sincronizado desde el
	# AdminDash) con assetPath, se usa EXACTAMENTE ese modelo 3D, su icono 2D, sus rotaciones
	# (rotX/rotY/rotZ) y su escala (scale). Si no existe entrada o no trae assetPath, se cae al
	# mapeo hardcodeado tradicional (compatibilidad total con enemigos existentes).
	var use_cfg_3d = enemy_cfg.has("assetPath") and str(enemy_cfg.get("assetPath", "")) != ""
	if use_cfg_3d:
		glb_path = enemy_cfg.assetPath
	else:
		# v255.15: CONFIGURACIÓN NORMALIZADA (Manual de Activos)
		match entity_type:
			1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13:
				glb_path = "res://assets/Enemigos/3D/Enemigo" + str(entity_type) + "/Enemigo" + str(entity_type) + ".glb"
				enemy_rot_offset = 90.0
				# Excepciones de rotación específicas detectadas en pruebas
				if entity_type == 7 or entity_type == 4: enemy_rot_offset = 180.0
				if entity_type == 6 or entity_type == 8: enemy_rot_offset = 0.0
				# v405: E2 y E3 (assets Tripo) tienen pose agachada con extremidades hacia el suelo.
				# Pitch negativo (eje Z local) los ergue para asemejarse a la pose de E1.
				# Ajustable: valores mas negativos => mas erguidos; 0 => sin cambio.
				if entity_type == 2: enemy_pitch_offset = 22.0
				if entity_type == 3: enemy_pitch_offset = 18.0
				
			101: # Lord Titán (Boss1)
				glb_path = "res://assets/Enemigos/3D/Bosses/Boss1/Boss1.glb"
				enemy_rot_offset = 90.0
				_enemy_scale = 6.0
			102: # Ancient Titán (Boss2)
				glb_path = "res://assets/Enemigos/3D/Bosses/Boss2/Boss2.glb"
				enemy_rot_offset = 90.0
				_enemy_scale = 6.0
			103: # Mechanic Boss (Boss3)
				glb_path = "res://assets/Enemigos/3D/Bosses/Boss3/Boss3.glb"
				enemy_rot_offset = 180.0
				_enemy_scale = 6.0
			104: # Stellar Guardian (Boss4)
				glb_path = "res://assets/Enemigos/3D/Bosses/Boss4/Animaciones/AnimacionesBoss4.glb"
				enemy_rot_offset = 180.0
				_enemy_scale = 6.0
			110: # Araña Robótica (Boss10)
				glb_path = "res://assets/Enemigos/3D/Bosses/Boss10/ArañaRobotica.glb"
				enemy_rot_offset = 0.0
				_enemy_scale = 1.8
			200: # Pilar Protector
				glb_path = "res://assets/Pilares/3D/Pilar1/Pilar1.glb"
				enemy_rot_offset = 0.0
				_enemy_scale = 9.0

	# if glb_path != "":
	# 	print("[CORE] Cargando Enemigo 3D: ", glb_path, " Tipo: ", entity_type)
	
	# v306.6: ELIMINACIÓN DE OPTIMIZACIÓN "SMART-JUMP"
	# Se fuerza siempre el setup visual para garantizar que world_root_3d se asocie al Viewport del mapa actual.
	# La optimización anterior fallaba al reciclar enemigos entre diferentes mapas o sesiones de pooling.

	set_meta("current_glb", glb_path)

	# Limpieza
	if is_instance_valid(sprite): sprite.queue_free(); sprite = null
	if is_instance_valid(anim_player): anim_player.queue_free()
	var poly_node = get_node_or_null("Polygon2D")
	if poly_node: poly_node.visible = false

	# Carga de Visual 3D
	if glb_path != "":
		for c in get_children():
			if "Viewport" in c.name or c is Sprite2D or c is Polygon2D or c.name == "Ship3DRender":
				c.queue_free()
		
		# v421.0: Animación opcional del enemigo (campo "animName" del config).
		# OJO: por bug de motor (freeze en SubViewport) solo funciona con "" (estático).
		var cfg_anim = ""
		if use_cfg_3d:
			cfg_anim = str(enemy_cfg.get("animName", ""))
		_setup_3d_visuals(glb_path, enemy_rot_offset, enemy_pitch_offset, cfg_anim)
		if is_instance_valid(_3d_model):
			# Conservar escala nativa del archivo original .glb pero multiplicada por 2.0 (o 6.0 si es Boss)
			# v420: La escala puede venir configurada desde el AdminDash (campo "scale" del enemigo)
			var current_scale = 2.0
			if entity_type >= 101:
				current_scale = 6.0
			if use_cfg_3d and enemy_cfg.has("scale"):
				current_scale = float(enemy_cfg.scale)
			_3d_model.scale = Vector3(current_scale, current_scale, current_scale)
			
			# v420: Rotaciones 3D data-driven desde el AdminDash (mismo patrón que las naves)
			var actual_model = _3d_model.get_child(0) if _3d_model.get_child_count() > 0 else null
			if actual_model:
				if use_cfg_3d and (enemy_cfg.has("rotX") or enemy_cfg.has("rotY") or enemy_cfg.has("rotZ")):
					actual_model.rotation_degrees = Vector3(
						float(enemy_cfg.get("rotX", 0)),
						float(enemy_cfg.get("rotY", 0)),
						float(enemy_cfg.get("rotZ", 0))
					)
				# v431: Corrección de posición Y únicamente (pies en el suelo para terrestres).
				# X/Z siempre en 0: el pivote del GLB ES el punto de referencia en el plano horizontal.
				# Desplazar X/Z amplificaría el offset x(scale) en el mundo 3D → bug visual grave.
				_apply_vertical_ground_correction(_3d_model, actual_model)
			_update_collision_size()
			return
		else:
			print("[VISUAL-WARN] Falló carga 3D para ", username, ". Usando fallback 2D.")


	# Fallback a 2D (v223.1: Rutas Corregidas 2D)
	# v420: Si la entrada del config trae un icono 2D, se usa en lugar del mapeo fijo
	if enemy_cfg.has("icon") and str(enemy_cfg.get("icon", "")) != "":
		path = enemy_cfg.icon
	else:
		match entity_type:
			1: path = "res://assets/Enemigos/2D/Enemigo1/Enemy1Map1.png"
			2: path = "res://assets/Enemigos/2D/Enemigo1/Enemy1Map1.png" # Fallback a E1
			3: path = "res://assets/Enemigos/2D/Enemigo2/Enemy2Map1.png" # Fallback a E2
			5: path = "res://assets/Enemigos/2D/Enemigo2/Enemy2Map1.png"
			8: path = "res://assets/Enemigos/2D/Enemigo3/Enemy3Map1.png"
			7: path = "res://assets/Enemigos/2D/Enemigo3/Enemy3Map1.png" # Fallback a E3
			9: path = "res://assets/Enemigos/2D/Enemigo1/Enemy1Map1.png" # Fallback a E1
			4: path = "res://assets/Enemigos/2D/Bosses/Boss1/Boss1.png"
			10: path = "res://assets/Enemigos/2D/Bosses/Boss2/Boss2.png"
			11: path = "res://assets/Enemigos/2D/Bosses/Boss3/Boss3.png"
			6: path = "res://assets/Enemigos/2D/Enemigo6/Enemigo6.png"
			104: path = "res://assets/Enemigos/2D/Bosses/Boss4/Boss4.png"
	
	if path == "": path = "res://assets/Enemigos/2D/Enemigo1/Enemy1Map1.png"
	
	if ResourceLoader.exists(path):
		sprite = Sprite2D.new(); sprite.name = "EnemySprite"
		var tex = load(path)
		sprite.texture = tex
		
		# Bosses tienen escala monumental (320px), minions normales (160px)
		var target_size = 320.0 if entity_type >= 4 else 160.0
		
		var s = target_size / max(tex.get_width(), tex.get_height())
		sprite.scale = Vector2(s, s)
		
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(sprite)
		
		# Ajustar el Hitbox base del objeto (que mide aprox 25px de largo originalmente)
		var col = get_node_or_null("CollisionPolygon2D")
		if is_instance_valid(col):
			var factor = (target_size * 0.85) / 25.0
			col.scale = Vector2(factor, factor)
	
	# Asegurarnos de borrar toda geometria fea que este de fondo o recargar
	_update_collision_size()
	queue_redraw()

func _update_animations():
	# v422.2: Para entidades no locales (enemigos/otros jugadores) donde 'velocity' no se actualiza
	# por el motor de físicas, calculamos la velocidad real basándonos en la distancia recorrida.
	var vel_len = velocity.length()
	var current_pos = global_position
	if _last_position_for_anim == Vector2.ZERO:
		_last_position_for_anim = current_pos
	else:
		var dist = _last_position_for_anim.distance_to(current_pos)
		var delta_time = get_process_delta_time()
		if delta_time > 0.0:
			# Si es un salto brusco (teletransporte), no distorsionamos la velocidad
			if dist < 1000.0:
				vel_len = dist / delta_time
		_last_position_for_anim = current_pos

	# 1. Animación del Sprite 2D (Fallback)
	if anim_player and is_instance_valid(sprite):
		# v191.55: REPOSO (Idle en bucle)
		if vel_len < 10.0:
			if anim_player.current_animation != "idle":
				anim_player.play("idle")
		else:
			# v210.181: Transición Inteligente Aceleración -> Máxima
			if anim_player.current_animation == "idle":
				anim_player.play("start_move")
			
			# Si ya terminó de arrancar, pasamos a modo Crucero (Run)
			if anim_player.current_animation == "start_move" and not anim_player.is_playing():
				anim_player.play("run")
			
			# Si nos movemos y no hay nada sonando, forzamos Run
			if anim_player.current_animation == "" or (not anim_player.is_playing() and vel_len > 100.0):
				anim_player.play("run")

	# 2. Animación del Modelo 3D (Dynamic Data-Driven)
	if is_instance_valid(_3d_anim_player):
		var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
		
		# Fallbacks por defecto para bosses importados desde Tripo (>= 104)
		var default_idle = "1" if entity_type >= 104 else "idle"
		var default_run = "5" if entity_type >= 104 else "run"
		var default_attack = "4" if entity_type >= 104 else "attack"
		
		var anim_idle = str(enemy_cfg.get("animIdle", default_idle))
		var anim_run = str(enemy_cfg.get("animRun", default_run))
		var anim_attack = str(enemy_cfg.get("animAttack", default_attack))
		
		var target_anim = anim_idle
		if get_meta("is_firing", false) or get_meta("is_casting", false):
			target_anim = anim_attack
		elif vel_len >= 15.0:
			target_anim = anim_run
			
		# v423.0: Soporte de secuencia de Idle por comas (ej. "1,2,6")
		if target_anim != _last_target_anim:
			_last_target_anim = target_anim
			if "," in target_anim:
				_idle_anims_list = target_anim.split(",")
				_current_idle_idx = 0
				var first_anim = _idle_anims_list[0].strip_edges()
				_play_3d_anim(first_anim)
			else:
				_idle_anims_list = []
				_play_3d_anim(target_anim)

func _play_3d_anim(anim_name_or_keyword: String):
	if not is_instance_valid(_3d_anim_player) or anim_name_or_keyword == "":
		return
		
	var anim_list = _3d_anim_player.get_animation_list()
	if anim_list.is_empty():
		return
		
	var target_anim_name = ""
		
	# 1. Comprobar si se especificó un índice numérico (soporta 1-indexed y 0-indexed)
	if anim_name_or_keyword.is_valid_int():
		var idx = anim_name_or_keyword.to_int()
		if idx >= 1 and idx <= anim_list.size():
			target_anim_name = anim_list[idx - 1]
		elif idx >= 0 and idx < anim_list.size():
			target_anim_name = anim_list[idx]
	
	# 2. Intento directo por nombre exacto si no se encontró por índice
	if target_anim_name == "" and _3d_anim_player.has_animation(anim_name_or_keyword):
		target_anim_name = anim_name_or_keyword
		
	# 3. Intento por coincidencia de palabra clave
	if target_anim_name == "":
		for anim in anim_list:
			if anim_name_or_keyword.to_lower() in anim.to_lower():
				target_anim_name = anim
				break

	if target_anim_name != "":
		var is_run_anim = "run" in anim_name_or_keyword.to_lower() or anim_name_or_keyword == "5"
		
		# Configurar el loop automático del recurso de animación (evita tener que configurarlo a mano en el importador)
		var anim_res = _3d_anim_player.get_animation(target_anim_name)
		if anim_res:
			var is_death = "die" in target_anim_name.to_lower() or "death" in target_anim_name.to_lower() or "derrota" in target_anim_name.to_lower()
			if not is_death:
				# Si es parte de una secuencia de múltiples idles, no se buclea para que termine y pase a la siguiente
				if _idle_anims_list.size() > 1 and not is_run_anim and not get_meta("is_firing", false):
					anim_res.loop_mode = Animation.LOOP_NONE
				else:
					anim_res.loop_mode = Animation.LOOP_LINEAR
			else:
				anim_res.loop_mode = Animation.LOOP_NONE

		# Ajustar dinámicamente la velocidad de la animación (speed_scale)
		# para que la caminata/correr coincida de forma natural con la velocidad real de la física
		var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
		if is_run_anim:
			# Obtenemos la velocidad real medida en el frame anterior
			var current_pos = global_position
			var vel_len = 0.0
			if _last_position_for_anim != Vector2.ZERO:
				var dist = _last_position_for_anim.distance_to(current_pos)
				var delta_time = get_process_delta_time()
				if delta_time > 0.0 and dist < 1000.0:
					vel_len = dist / delta_time
			
			var base_speed = float(enemy_cfg.get("speed", 250.0))
			if base_speed > 0.0:
				_3d_anim_player.speed_scale = clamp(vel_len / base_speed, 0.4, 1.8)
		else:
			_3d_anim_player.speed_scale = 1.0

		if _3d_anim_player.current_animation != target_anim_name:
			_3d_anim_player.play(target_anim_name)

# v210.161: Helper para limpiar visuales de equipo (evita duplicidad)
func _clear_all_equipment_visuals():
	# Buscar nodos de equipo bajo esta entidad y eliminarlos
	if is_instance_valid(sprite):
		for child in sprite.get_children():
			if child is Sprite2D or child is Node2D:
				# Si el nodo es de equipamiento, lo volamos
				if child.name.begins_with("Equip_") or child.is_in_group("ship_equipment"):
					child.queue_free()
	
	if is_instance_valid(_ui_wrapper):
		_ui_wrapper.queue_redraw()

func _apply_temp_speed_delta(prev_bonus: float, new_bonus: float):
	if "speed" in self:
		self.speed = maxf(10.0, self.speed - prev_bonus + new_bonus)

func _reapply_temp_speed_bonus():
	var prev_bonus = _temp_speed_bonus
	_temp_speed_bonus = maxf(0.0, _dash_speed_bonus + _turbo_speed_bonus)
	_apply_temp_speed_delta(prev_bonus, _temp_speed_bonus)

func _recycle_or_free_speed_vfx(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	if node.has_meta("pool_scene_path"):
		VFXSystem.recycle_vfx_to_pool(node)
	else:
		node.queue_free()

func _clear_turbo_vfx():
	if is_instance_valid(_turbo_vfx_node):
		_recycle_or_free_speed_vfx(_turbo_vfx_node)
	_turbo_vfx_node = null

func _fade_and_clear_turbo_vfx():
	if not is_instance_valid(_turbo_vfx_node):
		_turbo_vfx_node = null
		return
	var vfx_ref: Node3D = _turbo_vfx_node
	_turbo_vfx_node = null
	if vfx_ref.has_method("stop_and_fade"):
		vfx_ref.stop_and_fade(0.32)
		var tw := vfx_ref.create_tween()
		tw.tween_interval(0.55)
		tw.tween_callback(func(): _recycle_or_free_speed_vfx(vfx_ref))
	else:
		_recycle_or_free_speed_vfx(vfx_ref)

func _clear_hyper_vfx():
	if is_instance_valid(_hyper_vfx_node):
		_recycle_or_free_speed_vfx(_hyper_vfx_node)
	_hyper_vfx_node = null

func _fade_and_clear_hyper_vfx():
	if not is_instance_valid(_hyper_vfx_node):
		_hyper_vfx_node = null
		return
	var vfx_ref: Node3D = _hyper_vfx_node
	_hyper_vfx_node = null
	if vfx_ref.has_method("stop_and_fade"):
		vfx_ref.stop_and_fade(0.3)
		var tw := vfx_ref.create_tween()
		tw.tween_interval(0.5)
		tw.tween_callback(func(): _recycle_or_free_speed_vfx(vfx_ref))
	else:
		_recycle_or_free_speed_vfx(vfx_ref)

func _clear_temp_speed_buffs():
	_dash_timer = 0.0
	_dash_speed_bonus = 0.0
	_turbo_active = false
	_turbo_elapsed = 0.0
	_turbo_speed_bonus = 0.0
	_turbo_cfg.clear()
	_clear_turbo_vfx()
	_clear_hyper_vfx()
	_reapply_temp_speed_bonus()

func _apply_speed_curve_ratio(ratio: float, curve: String) -> float:
	var r = clampf(ratio, 0.0, 1.0)
	if curve == "smooth":
		return r * r * (3.0 - 2.0 * r)
	return r

func _eval_progressive_turbo_bonus(cfg: Dictionary, elapsed_s: float) -> float:
	if elapsed_s < 0.0:
		return 0.0
	var elapsed_ms = elapsed_s * 1000.0
	var start_spd = maxf(0.0, float(cfg.get("startSpeed", 0.0)))
	var max_spd = maxf(0.0, float(cfg.get("maxSpeed", cfg.get("speed", 280.0))))
	var ramp_up_ms = maxf(0.0, float(cfg.get("rampUpMs", 1500.0)))
	var hold_max_ms = maxf(0.0, float(cfg.get("holdMaxMs", 500.0)))
	var ramp_down_ms = maxf(0.0, float(cfg.get("rampDownMs", 2000.0)))
	var curve = str(cfg.get("speedCurve", "linear"))

	if elapsed_ms < ramp_up_ms and ramp_up_ms > 0.0:
		var r = _apply_speed_curve_ratio(elapsed_ms / ramp_up_ms, curve)
		return start_spd + (max_spd - start_spd) * r
	var after_hold = ramp_up_ms + hold_max_ms
	if elapsed_ms < after_hold:
		return max_spd
	var total_ms = after_hold + ramp_down_ms
	if elapsed_ms < total_ms and ramp_down_ms > 0.0:
		var down_elapsed = elapsed_ms - after_hold
		var r = _apply_speed_curve_ratio(down_elapsed / ramp_down_ms, curve)
		return max_spd * (1.0 - r)
	return 0.0

func _get_live_skill_cfg(skill_key: String) -> Dictionary:
	if NetworkManager and "server_config" in NetworkManager and typeof(NetworkManager.server_config) == TYPE_DICTIONARY and NetworkManager.server_config.has("skillsData"):
		var srv_skills = NetworkManager.server_config["skillsData"]
		if typeof(srv_skills) == TYPE_DICTIONARY and srv_skills.has(skill_key) and typeof(srv_skills[skill_key]) == TYPE_DICTIONARY:
			return srv_skills[skill_key]
	if GameConstants and "SKILLS_DATA" in GameConstants and GameConstants.SKILLS_DATA.has(skill_key) and typeof(GameConstants.SKILLS_DATA[skill_key]) == TYPE_DICTIONARY:
		return GameConstants.SKILLS_DATA[skill_key]
	return {}

func _resolve_turbo_config(cfg_in: Dictionary = {}) -> Dictionary:
	var base_cfg = _get_live_skill_cfg("TURBO-IMPULSO")
	var merged = {}
	if typeof(base_cfg) == TYPE_DICTIONARY:
		merged = base_cfg.duplicate()
	if typeof(cfg_in) == TYPE_DICTIONARY:
		for k in cfg_in.keys():
			merged[k] = cfg_in[k]

	var max_spd = maxf(0.0, float(merged.get("maxSpeed", merged.get("speed", 280.0))))
	var start_spd = maxf(0.0, float(merged.get("startSpeed", 0.0)))
	var ramp_up_ms = maxf(0.0, float(merged.get("rampUpMs", 1500.0)))
	var hold_max_ms = maxf(0.0, float(merged.get("holdMaxMs", 500.0)))
	var ramp_down_ms = maxf(0.0, float(merged.get("rampDownMs", 2000.0)))
	var curve = str(merged.get("speedCurve", "smooth"))
	if curve != "linear":
		curve = "smooth"

	var total_ms = ramp_up_ms + hold_max_ms + ramp_down_ms
	if total_ms <= 0.0:
		var fallback_dur = float(merged.get("duration", 3000.0))
		if fallback_dur > 0.0 and fallback_dur < 50.0:
			fallback_dur *= 1000.0
		total_ms = maxf(200.0, fallback_dur)
		ramp_down_ms = total_ms

	return {
		"startSpeed": start_spd,
		"maxSpeed": max_spd,
		"rampUpMs": ramp_up_ms,
		"holdMaxMs": hold_max_ms,
		"rampDownMs": ramp_down_ms,
		"speedCurve": curve,
		"totalSec": total_ms / 1000.0
	}

func _spawn_turbo_particles(duration_sec: float, resolved_cfg: Dictionary = {}):
	_clear_turbo_vfx()
	if not is_instance_valid(_3d_model):
		return
	if _vfx_turbo_impulse_scene == null:
		_vfx_turbo_impulse_scene = load("res://VFX/scenes/VFX_Turbo_Impulse.tscn") as PackedScene
	var vfx: Node3D = VFXSystem.get_vfx_from_pool(_vfx_turbo_impulse_scene) as Node3D
	if not is_instance_valid(vfx):
		return
	vfx.visible = true
	vfx.scale = Vector3(0.65, 0.65, 0.65)
	vfx.position = Vector3(0.0, 0.08, 0.0)
	_3d_model.add_child(vfx)
	_turbo_vfx_node = vfx

	var r_up: float = maxf(0.0, float(resolved_cfg.get("rampUpMs", 1500.0)) / 1000.0)
	var h_max: float = maxf(0.0, float(resolved_cfg.get("holdMaxMs", 1500.0)) / 1000.0)
	var r_dn: float = maxf(0.0, float(resolved_cfg.get("rampDownMs", 1000.0)) / 1000.0)
	var is_local_ent: bool = is_in_group("player")
	if vfx.has_method("start_turbo"):
		vfx.start_turbo(r_up, h_max, r_dn, is_local_ent)

	if not is_local_ent:
		var tw_free := vfx.create_tween()
		tw_free.tween_interval(maxf(0.2, duration_sec))
		var self_ref: WeakRef = weakref(self)
		tw_free.tween_callback(func():
			var ent = self_ref.get_ref()
			if is_instance_valid(ent) and ent._turbo_vfx_node == vfx:
				ent._fade_and_clear_turbo_vfx()
			elif is_instance_valid(vfx):
				_recycle_or_free_speed_vfx(vfx)
		)

func _spawn_hyper_dash_particles(duration_sec: float = 4.0):
	_clear_hyper_vfx()
	if not is_instance_valid(_3d_model):
		return
	if _vfx_hyper_dash_scene == null:
		_vfx_hyper_dash_scene = load("res://VFX/scenes/VFX_Hyper_Dash.tscn") as PackedScene
	var vfx: Node3D = VFXSystem.get_vfx_from_pool(_vfx_hyper_dash_scene) as Node3D
	if not is_instance_valid(vfx):
		return
	vfx.visible = true
	vfx.scale = Vector3(0.65, 0.65, 0.65)
	vfx.position = Vector3(0.0, 0.08, 0.0)
	_3d_model.add_child(vfx)
	_hyper_vfx_node = vfx

	if vfx.has_method("start_dash"):
		vfx.start_dash()

	if not is_in_group("player"):
		var tw_free := vfx.create_tween()
		tw_free.tween_interval(maxf(0.2, duration_sec))
		var self_ref: WeakRef = weakref(self)
		tw_free.tween_callback(func():
			var ent = self_ref.get_ref()
			if is_instance_valid(ent) and ent._hyper_vfx_node == vfx:
				ent._fade_and_clear_hyper_vfx()
			elif is_instance_valid(vfx):
				_recycle_or_free_speed_vfx(vfx)
		)

func _apply_progressive_turbo(cfg_in: Dictionary = {}):
	var resolved = _resolve_turbo_config(cfg_in)
	_turbo_cfg = resolved
	_turbo_elapsed = 0.0
	_turbo_active = true
	_turbo_speed_bonus = _eval_progressive_turbo_bonus(_turbo_cfg, 0.0)
	_reapply_temp_speed_bonus()
	var total_sec = float(_turbo_cfg.get("totalSec", 4.0))
	set_debuff_timer("turbo", total_sec)
	if has_method("_spawn_damage_text"):
		var spd_icon = get_action_icon_texture("TURBO-IMPULSO")
		_spawn_damage_text("+VEL PROGRESIVA", Color(1.0, 0.86, 0.22), spd_icon, true, _norm_action_key("TURBO-IMPULSO"))
	_spawn_turbo_particles(total_sec, resolved)

func _apply_dash(power_value: float, duration_override: float = -1.0):
	var dash_duration = 0.6
	var bonus = maxf(0.0, power_value)
	var live_dash_cfg = _get_live_skill_cfg("HYPER-DASH")
	if duration_override > 0.0:
		dash_duration = duration_override
	elif not live_dash_cfg.is_empty():
		if live_dash_cfg.has("duration"):
			dash_duration = float(live_dash_cfg["duration"])
		if live_dash_cfg.has("speed") and bonus <= 0.0:
			bonus = float(live_dash_cfg["speed"])
	if dash_duration > 50.0:
		dash_duration = dash_duration / 1000.0
	dash_duration = maxf(0.05, dash_duration)

	_dash_speed_bonus = bonus
	_dash_timer = dash_duration
	_reapply_temp_speed_bonus()
	set_debuff_timer("hyper_dash", dash_duration)
	if has_method("_spawn_damage_text"):
		var spd_icon = get_action_icon_texture("HYPER-DASH")
		_spawn_damage_text("+VEL", Color(0.35, 0.9, 1.0), spd_icon, true, _norm_action_key("HYPER-DASH"))
	_spawn_hyper_dash_particles(dash_duration)

func play_skill_vfx(skill_name: String, amount: float = 0.0, skill_params: Dictionary = {}):
	# Mostrar siempre los números de retroalimentación
	if has_method("_spawn_damage_text"):
		var disp_amt = roundi(amount)
		if skill_name == "ESCUDO CELULAR": _spawn_damage_text("+" + str(disp_amt), Color.AQUA)
		elif (skill_name == "AUTO-REPARACIÓN" or skill_name == "NANO-REGENERACIÓN") and is_in_group("player"): _spawn_damage_text("+" + str(disp_amt), Color.GREEN)
		elif (skill_name == "BALIZA DE CURACION" or skill_name == "VÍNCULO VITAL") and is_in_group("enemies"): _spawn_damage_text("+" + str(disp_amt), Color.GREEN)
		elif skill_name == "TURBO-IMPULSO":
			var spd_icon_t = get_action_icon_texture(skill_name)
			_spawn_damage_text("+VEL PROGRESIVA", Color(1.0, 0.86, 0.22), spd_icon_t, true, _norm_action_key(skill_name))
		elif skill_name == "HYPER-DASH":
			var spd_icon_h = get_action_icon_texture(skill_name)
			_spawn_damage_text("+VEL", Color(0.35, 0.9, 1.0), spd_icon_h, true, _norm_action_key(skill_name))
	match skill_name:
		"TURBO-IMPULSO":
			if is_in_group("player"):
				_apply_progressive_turbo(skill_params)
			else:
				var resolved = _resolve_turbo_config(skill_params)
				_spawn_turbo_particles(float(resolved.get("totalSec", 4.0)), resolved)
		"HYPER-DASH":
			if is_in_group("player"):
				var dur_ms = float(skill_params.get("duration", -1.0))
				var dur_sec = (dur_ms / 1000.0) if dur_ms > 50.0 else dur_ms
				_apply_dash(float(skill_params.get("speed", amount)), dur_sec)
			else:
				var rem_dur = float(skill_params.get("duration", -1.0))
				if rem_dur <= 0.0:
					var live_hd = _get_live_skill_cfg("HYPER-DASH")
					if not live_hd.is_empty():
						rem_dur = float(live_hd.get("duration", 4000.0))
				if rem_dur > 50.0:
					rem_dur = rem_dur / 1000.0
				_spawn_hyper_dash_particles(maxf(0.2, rem_dur))
		"ESCUDO CELULAR":
			_spawn_shield_cellular_vfx()

		"AUTO-REPARACIÓN":
			_spawn_heal_leaves_vfx()

		"NANO-REGENERACIÓN":
			heal_visual_timer = _get_skill_duration(skill_name, skill_params, 5.0) # Escudo verde durante los ticks de curación

		"REGENERACIÓN ALFA":
			pass
		
		"SMOKE-BOMB":
			pass # La visual es gestionada por World.gd de forma global

		
		"TAUNT_ACTIVATE":
			# El VFX 3D autoritativo de Provocación (posición y radio reales) se dispara
			# una sola vez desde EntityManager._on_taunt_event() al recibir el evento del servidor.
			pass
				
		"FROST-TRAIL", "FROST_ACTIVATE":
			var _now_frost := Time.get_ticks_msec() / 1000.0
			if _now_frost - float(get_meta("frost_vfx_last", -10.0)) > 0.6:
				set_meta("frost_vfx_last", _now_frost)
				_play_frost_activate_vfx()
		"INVULNERABILIDAD":
			invulnerable_timer = _get_skill_duration("INVULNERABILIDAD", {}, 2.0) # Activar visual 3D amarilla
			print("[SKILL] Activando visual de INVULNERABILIDAD para: ", username)
		"BLINK_OUT":
			# v3.2: Desaparición con VFX de implosión/salida de energía
			_spawn_blink_vfx(global_position, "out")
			modulate.a = 0.0
			if is_instance_valid(_3d_model): _3d_model.visible = false
			if is_instance_valid(accessory_pivot_3d): accessory_pivot_3d.visible = false
			if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = false
		"BLINK_IN":
			# v3.2: Reaparición con destello de llegada y chispas 3D de fricción
			_spawn_blink_vfx(global_position, "in")
			modulate.a = 1.0
			if is_instance_valid(_3d_model): _3d_model.visible = true
			if is_instance_valid(accessory_pivot_3d): accessory_pivot_3d.visible = true
			if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = true
			_trigger_hit_flash(Color(2.2, 1.6, 0.6))
			var tw = create_tween()
			tw.tween_property(self, "modulate", Color(2.5, 2.0, 1.2, 1.0), 0.0)
			tw.tween_property(self, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.15)
		"STRANGE_DIMENSION_PORTAL":
			# v900.0: Efecto Dimensión Extraña — Portal violeta/tenebroso
			set_meta("strange_dimension_active", true)
			modulate = Color(0.3, 0.1, 0.5, 1.0)
			if is_instance_valid(_3d_model):
				_3d_model.visible = true
				# Crear material violeta para el overlay
				var violet_mat = StandardMaterial3D.new()
				violet_mat.albedo_color = Color(0.3, 0.1, 0.5, 0.6)
				violet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				violet_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				violet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_current_applied_overlay = violet_mat
				_apply_material_recursive(_3d_model, violet_mat, true)
			if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = true
			# Spawnear VFX del portal
			if is_instance_valid(world_root_3d):
				_spawn_strange_dimension_vfx()
			# Iniciar tween de entrada a dimensión
			var tw = create_tween()
			tw.tween_property(self, "modulate", Color(0.15, 0.05, 0.35, 1.0), 1.0)
			tw.tween_callback(func():
				if is_instance_valid(self) and (in_strange_dimension or is_in_strange_dimension or self.has_meta("strange_dimension_active")):
					self.modulate = Color(0.1, 0.03, 0.25, 1.0)
			)
		"STRANGE_DIMENSION_EXIT":
			# Salir de la dimensión extraña — restaurar colores normales
			if has_meta("strange_dimension_active"):
				remove_meta("strange_dimension_active")
			modulate = Color.WHITE
			if is_instance_valid(sprite) and not _has_any_status_color():
				sprite.modulate = Color.WHITE
			if is_instance_valid(_3d_model):
				_apply_material_recursive(_3d_model, null, false)
				_apply_material_recursive(_3d_model, null, true)
			for s in _3d_spheres:
				if is_instance_valid(s):
					_apply_material_recursive(s, null, false)
					_apply_material_recursive(s, null, true)
			_current_applied_overlay = null
			_current_applied_next_pass = null
			_restore_default_overlay()
			if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = true
			if is_instance_valid(_3d_model): _3d_model.visible = true
			var tw = create_tween()
			tw.tween_property(self, "modulate", Color.WHITE, 0.2)
			tw.tween_callback(func():
				if is_instance_valid(self):
					self.modulate = Color.WHITE
					if is_instance_valid(self._3d_model):
						_apply_material_recursive(self._3d_model, null, false)
						_apply_material_recursive(self._3d_model, null, true)
					self._restore_default_overlay()
			)


# ==============================================================================
# BLINK (Destello) - Chispas de Fricción 3D (Estilo roce de piedras)
# Efecto 100% volumétrico en el SubViewport: sin quads planos, sin billboards
# cuadrados con bordes cortados, con gravedad física y fragmentos de roca en 3D.
# ==============================================================================
func _blink_glow_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.add_point(0.4, Color(1.0, 0.75, 0.3, 0.6))
	grad.set_color(grad.get_point_count() - 1, Color(0.8, 0.2, 0.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex

func _blink_vfx_layer() -> Node2D:
	var host: Node = null
	var world = get_tree().get_first_node_in_group("world_node") if get_tree() else null
	if is_instance_valid(world) and "entities_node" in world:
		var en = world.get("entities_node")
		if is_instance_valid(en):
			host = en
	if host == null:
		host = get_parent()
	if not is_instance_valid(host):
		return null
	var layer = host.get_node_or_null(^"BlinkVFXLayer")
	if not is_instance_valid(layer):
		layer = Node2D.new()
		layer.name = "BlinkVFXLayer"
		layer.z_index = 5
		host.add_child(layer)
	return layer as Node2D

func _spawn_blink_vfx(at_pos: Vector2, mode: String) -> void:
	var current_map = _get_map_node()
	var is_single = get_meta("is_single_world", false)
	var has_3d = is_single and is_instance_valid(current_map) and is_instance_valid(current_map.get("sub_viewport"))
	var is_out := (mode == "out")

	if has_3d:
		var sub_vp = current_map.get("sub_viewport")
		var s_factor: float = current_map.scale_factor if "scale_factor" in current_map else 0.02
		var correction_z: float = current_map.correction_z if "correction_z" in current_map else 1.41421356
		
		var y_pos: float = 0.5
		if is_instance_valid(world_root_3d):
			y_pos = maxf(world_root_3d.position.y, 0.3)
		
		var pos_3d = Vector3(at_pos.x * s_factor, y_pos, at_pos.y * s_factor * correction_z)
		
		var burst_3d = Node3D.new()
		burst_3d.name = "BlinkBurst3D_" + mode
		burst_3d.position = pos_3d
		sub_vp.add_child(burst_3d)

		if is_out:
			# ==================================================================
			# SALIDA (Warp Out): Chispas violentas de roce entre rocas 3D
			# ==================================================================
			# 1. Luz de fricción dinámica e intensa
			var light = OmniLight3D.new()
			light.omni_range = 8.0
			light.light_energy = 3.6
			light.light_color = Color(1.0, 0.72, 0.28)
			burst_3d.add_child(light)
			var tw_l = burst_3d.create_tween()
			tw_l.tween_property(light, "light_energy", 0.0, 0.15)

			# 2. Núcleo volumétrico 3D de ignición instantánea (SphereMesh)
			var core_sphere = MeshInstance3D.new()
			var sphere_m = SphereMesh.new()
			sphere_m.radius = 0.16
			sphere_m.height = 0.32
			sphere_m.radial_segments = 10
			sphere_m.rings = 5
			core_sphere.mesh = sphere_m
			var c_mat = StandardMaterial3D.new()
			c_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			c_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
			c_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			c_mat.albedo_color = Color(3.2, 2.5, 1.4, 0.95)
			core_sphere.material_override = c_mat
			burst_3d.add_child(core_sphere)

			var tw_c = burst_3d.create_tween()
			tw_c.tween_property(core_sphere, "scale", Vector3(2.2, 2.2, 2.2), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_c.parallel().tween_property(c_mat, "albedo_color:a", 0.0, 0.12)

			# 3. Chispas incandescentes de roce entre rocas (Esferas 3D con parábola y gravedad)
			var sparks = CPUParticles3D.new()
			sparks.amount = 52
			sparks.lifetime = 0.5
			sparks.one_shot = true
			sparks.explosiveness = 0.97
			sparks.direction = Vector3(0, 1, 0)
			sparks.spread = 180.0
			sparks.gravity = Vector3(0, -9.8, 0)
			sparks.initial_velocity_min = 4.5
			sparks.initial_velocity_max = 10.2
			sparks.damping_min = 3.0
			sparks.damping_max = 5.5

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

			var spark_ramp = Gradient.new()
			spark_ramp.set_color(0, Color(3.2, 2.8, 1.8, 1.0))
			spark_ramp.add_point(0.2, Color(2.6, 1.6, 0.3, 1.0))
			spark_ramp.add_point(0.55, Color(2.0, 0.7, 0.08, 0.85))
			spark_ramp.add_point(0.85, Color(1.0, 0.2, 0.02, 0.35))
			spark_ramp.set_color(spark_ramp.get_point_count() - 1, Color(0.2, 0.0, 0.0, 0.0))
			sparks.color_ramp = spark_ramp

			burst_3d.add_child(sparks)
			sparks.emitting = true

			# 4. Esquirlas y fragmentos de roca en 3D (BoxMesh volteando con rotación angular)
			var rock_chips = CPUParticles3D.new()
			rock_chips.amount = 18
			rock_chips.lifetime = 0.55
			rock_chips.one_shot = true
			rock_chips.explosiveness = 0.98
			rock_chips.direction = Vector3(0, 1, 0)
			rock_chips.spread = 160.0
			rock_chips.gravity = Vector3(0, -11.5, 0)
			rock_chips.initial_velocity_min = 2.8
			rock_chips.initial_velocity_max = 6.8
			rock_chips.damping_min = 2.0
			rock_chips.damping_max = 4.0
			rock_chips.angular_velocity_min = -18.0
			rock_chips.angular_velocity_max = 18.0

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
			rock_chips.mesh = chip_mesh

			var chip_ramp = Gradient.new()
			chip_ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
			chip_ramp.add_point(0.6, Color(0.8, 0.5, 0.3, 0.9))
			chip_ramp.set_color(chip_ramp.get_point_count() - 1, Color(0.25, 0.15, 0.1, 0.0))
			rock_chips.color_ramp = chip_ramp

			burst_3d.add_child(rock_chips)
			rock_chips.emitting = true

			var tw_clean = burst_3d.create_tween()
			tw_clean.tween_interval(0.6)
			tw_clean.tween_callback(burst_3d.queue_free)
		else:
			# ==================================================================
			# LLEGADA (Warp In): Aterrizaje más leve, polvareda suave 3D y brillo cálido
			# CERO planos 2D o quads cortados: pura geometría tridimensional suave.
			# ==================================================================
			# 1. Luz de aterrizaje tenue y suave
			var light = OmniLight3D.new()
			light.omni_range = 5.5
			light.light_energy = 1.6
			light.light_color = Color(1.0, 0.82, 0.45)
			burst_3d.add_child(light)
			var tw_l = burst_3d.create_tween()
			tw_l.tween_property(light, "light_energy", 0.0, 0.22)

			# 2. Pequeña condensación suave de llegada a ras de suelo (SphereMesh)
			var land_sphere = MeshInstance3D.new()
			var land_mesh = SphereMesh.new()
			land_mesh.radius = 0.12
			land_mesh.height = 0.16
			land_mesh.radial_segments = 10
			land_mesh.rings = 5
			land_sphere.mesh = land_mesh
			land_sphere.position.y = -0.15
			var lm_mat = StandardMaterial3D.new()
			lm_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			lm_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
			lm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lm_mat.albedo_color = Color(2.0, 1.5, 0.8, 0.75)
			land_sphere.material_override = lm_mat
			burst_3d.add_child(land_sphere)

			var tw_ls = burst_3d.create_tween()
			tw_ls.tween_property(land_sphere, "scale", Vector3(1.8, 0.4, 1.8), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_ls.parallel().tween_property(lm_mat, "albedo_color:a", 0.0, 0.18)

			# 3. Micro polvo 3D volumétrico suave a ras de suelo (sin planos cortados)
			var dust = CPUParticles3D.new()
			dust.amount = 18
			dust.lifetime = 0.42
			dust.one_shot = true
			dust.explosiveness = 0.92
			dust.direction = Vector3(1, 0.1, 1)
			dust.spread = 180.0
			dust.gravity = Vector3(0, -1.2, 0)
			dust.initial_velocity_min = 1.2
			dust.initial_velocity_max = 2.4
			dust.damping_min = 4.0
			dust.damping_max = 6.0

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

			var dust_ramp = Gradient.new()
			dust_ramp.set_color(0, Color(0.85, 0.75, 0.6, 0.5))
			dust_ramp.add_point(0.4, Color(0.75, 0.65, 0.5, 0.35))
			dust_ramp.set_color(dust_ramp.get_point_count() - 1, Color(0.5, 0.4, 0.3, 0.0))
			dust.color_ramp = dust_ramp

			burst_3d.add_child(dust)
			dust.emitting = true

			# 4. Chispitas tenues remanentes de aterrizaje
			var settle_sparks = CPUParticles3D.new()
			settle_sparks.amount = 14
			settle_sparks.lifetime = 0.35
			settle_sparks.one_shot = true
			settle_sparks.explosiveness = 0.90
			settle_sparks.direction = Vector3(0, 1, 0)
			settle_sparks.spread = 120.0
			settle_sparks.gravity = Vector3(0, -7.0, 0)
			settle_sparks.initial_velocity_min = 1.4
			settle_sparks.initial_velocity_max = 3.2
			settle_sparks.damping_min = 2.5
			settle_sparks.damping_max = 4.5

			var s_spark_m = SphereMesh.new()
			s_spark_m.radius = 0.025
			s_spark_m.height = 0.05
			s_spark_m.radial_segments = 6
			s_spark_m.rings = 3
			var ss_mat = StandardMaterial3D.new()
			ss_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			ss_mat.blend_mode = StandardMaterial3D.BLEND_MODE_ADD
			ss_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ss_mat.vertex_color_use_as_albedo = true
			s_spark_m.material = ss_mat
			settle_sparks.mesh = s_spark_m

			var ss_ramp = Gradient.new()
			ss_ramp.set_color(0, Color(2.4, 1.8, 0.8, 0.9))
			ss_ramp.add_point(0.4, Color(1.8, 1.0, 0.2, 0.7))
			ss_ramp.set_color(ss_ramp.get_point_count() - 1, Color(0.8, 0.2, 0.0, 0.0))
			settle_sparks.color_ramp = ss_ramp

			burst_3d.add_child(settle_sparks)
			settle_sparks.emitting = true

			var tw_clean = burst_3d.create_tween()
			tw_clean.tween_interval(0.55)
			tw_clean.tween_callback(burst_3d.queue_free)
	else:
		# Fallback 2D sin lienzo 3D
		var layer := _blink_vfx_layer()
		if layer != null:
			var burst_2d := Node2D.new()
			burst_2d.name = "BlinkBurst2D"
			layer.add_child(burst_2d)
			burst_2d.global_position = at_pos
			
			var core := Sprite2D.new()
			core.texture = _blink_glow_texture()
			core.modulate = Color(2.5, 1.6, 0.4, 1.0) if is_out else Color(1.8, 1.4, 0.6, 0.8)
			core.scale = Vector2(0.8, 0.8) if is_out else Vector2(0.5, 0.5)
			burst_2d.add_child(core)
			
			var tw_2d = burst_2d.create_tween()
			var target_scale = Vector2(1.8, 1.8) if is_out else Vector2(1.2, 1.2)
			tw_2d.tween_property(core, "scale", target_scale, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_2d.parallel().tween_property(core, "modulate:a", 0.0, 0.18)
			tw_2d.tween_callback(burst_2d.queue_free)

	print("[BLINK VFX 3D] ", mode, " @ ", at_pos)


func _frost_ring(base_radius: float, width: float, dur: float, scale_to: float) -> void:
	_ensure_entity_vfx_static_cache()
	var ring := Line2D.new()
	var pts := PackedVector2Array()
	for i in range(49):
		var ang := TAU * float(i) / 48.0
		var wob := 1.0 + 0.05 * sin(ang * 5.0)
		pts.append(Vector2(cos(ang), sin(ang)) * base_radius * wob)
	ring.points = pts
	ring.width = width
	ring.default_color = Color(0.78, 0.94, 1.0, 0.95)
	ring.antialiased = true
	ring.material = _frost_line_mat
	ring.z_index = 6
	add_child(ring)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector2(scale_to, scale_to), dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)

func _play_frost_activate_vfx() -> void:
	_ensure_entity_vfx_static_cache()
	_frost_ring(30.0, 3.5, 0.5, 3.2)
	_frost_ring(17.0, 2.2, 0.42, 2.4)
	if is_instance_valid(_3d_model):
		var parts := CPUParticles3D.new()
		parts.one_shot = true
		parts.amount = 30
		parts.lifetime = 0.6
		parts.explosiveness = 0.8
		parts.mesh = _frost_mesh
		parts.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		parts.emission_sphere_radius = 0.7
		parts.direction = Vector3.UP
		parts.spread = 70.0
		parts.initial_velocity_min = 2.0
		parts.initial_velocity_max = 4.5
		parts.gravity = Vector3(0, -1.5, 0)
		parts.scale_amount_min = 0.6
		parts.scale_amount_max = 1.3
		parts.color_ramp = _frost_grad
		parts.position = Vector3(0, 0.2, 0)
		_3d_model.add_child(parts)
		parts.emitting = true
		var twp := create_tween()
		twp.tween_interval(parts.lifetime + 0.4)
		twp.tween_callback(func():
			if is_instance_valid(parts):
				parts.visible = false
				if parts.get_parent(): parts.get_parent().remove_child(parts)
				parts.queue_free()
		)

# v219.70: SISTEMA DE RENDERIZADO 3D SOBRE 2D (EXPERIMENTAL)
func _setup_3d_visuals(glb_path: String, rot_offset: float = 0.0, pitch_offset: float = 0.0, auto_anim: String = ""):
	# print("[3D] Inicializando renderizado para: ", glb_path)
	
	# v306.4: Evitar duplicaciones de naves huérfanas al reconstruir el layout 3D en cambios de mapa
	ult_heal_buff_timer = 0.0
	_ult_heal_buff_particles = null
	ult_phantom_timer = 0.0
	_ult_phantom_vfx = null
	ult_overclock_timer = 0.0
	_ult_overclock_vfx = null
	_safe_free_world_root_3d()
	_3d_propulsion = null
	_3d_propulsion_extra = []
	_3d_propulsion_jets = []
	_prop_mesh_mat = null
	_prop_proc_mat = null
	_prop_sparks = null
	_prop_sparks_extra = []
	_prop_spark_mat = null
	_prop_color_tier = -1
	_prop_ignition = 0.0
	_3d_anim_player = null
	_current_applied_overlay = null
	_current_applied_next_pass = null
	
	# Detectar si hay un lienzo 3D global en el mapa actual
	var current_map = get_tree().get_first_node_in_group("map")
	var is_single_world = false
	var target_viewport = null
	var map_scale = 0.02
	
	if is_instance_valid(current_map):
		if "sub_viewport" in current_map and is_instance_valid(current_map.sub_viewport):
			is_single_world = true
			target_viewport = current_map.sub_viewport
			if "scale_factor" in current_map:
				map_scale = current_map.scale_factor
				
	set_meta("is_single_world", is_single_world)
	set_meta("map_scale", map_scale)
	
	# 1. Crear el contenedor del Viewport con su propio mundo 3D (Sólo si NO usamos el Lienzo 3D Único)
	var viewport = null
	var res = 256
	if not is_single_world:
		# Resolucion dinamica segun calidad grafica (SettingsManager)
		var quality = 1
		if get_node_or_null("/root/SettingsManager"):
			quality = SettingsManager.get_graphics_quality()
			
		res = 256 # Calidad media por defecto
		if is_in_group("player") or (is_in_group("enemies") and entity_type >= 4):
			res = 512
			
		match quality:
			0: # Baja (Celulares)
				res = 128 if not is_in_group("player") else 256
			1: # Media (Recomendado)
				res = 256 if not is_in_group("player") else 512
			2: # Alta (Gama Alta - Calidad Original Máxima)
				res = 1024
				
		viewport = SubViewport.new()
		viewport.size = Vector2i(res, res)
		viewport.transparent_bg = true
		viewport.own_world_3d = true 
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		
		# OPTIMIZACION MASIVA: Apagar cálculos innecesarios del motor 3D
		viewport.positional_shadow_atlas_size = 0
		if "use_hdr_3d" in viewport: viewport.use_hdr_3d = false
		if "msaa_3d" in viewport: viewport.msaa_3d = Viewport.MSAA_DISABLED
		if "screen_space_aa" in viewport: viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		
		add_child(viewport)
		_cached_viewport = viewport # Cache para frustum culling
	else:
		_cached_viewport = null

	# Asegurar que el sprite principal esté en la escena y configurado (Sólo visible si no es Lienzo Único)
	if is_instance_valid(sprite):
		if not sprite.get_parent():
			add_child(sprite)
		sprite.z_index = 10 # BIEN ARRIBA
		sprite.name = "Ship3DRender"
		sprite.visible = not is_single_world
	else:
		sprite = Sprite2D.new()
		sprite.name = "Ship3DRender"
		sprite.z_index = 10
		add_child(sprite)
		sprite.visible = not is_single_world
	
	# 2. Crear la escena 3D interna
	var node3d = Node3D.new()
	if is_single_world:
		target_viewport.add_child(node3d)
	else:
		viewport.add_child(node3d)
	world_root_3d = node3d
	
	# PIVOTE INDEPENDIENTE (Igual que en 2D)
	accessory_pivot_3d = Node3D.new()
	accessory_pivot_3d.name = "AccessoryPivot"
	node3d.add_child(accessory_pivot_3d)
	
	# Entorno con luz ambiental azulada espacial (Garantía de visibilidad - Sólo si es Viewport local)
	if not is_single_world:
		var env = WorldEnvironment.new()
		var world_env = Environment.new()
		world_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		world_env.ambient_light_color = Color(0.2, 0.2, 0.35)
		world_env.ambient_light_energy = 0.6
		world_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment = world_env
		node3d.add_child(env)
	
	# Instanciar el modelo GLB precargado o fallback (caché centralizada)
	var model_scene = VFXSystem.get_cached_resource(glb_path)
		
	if model_scene:
		var model = model_scene.instantiate()
		_clean_internal_lights(model)
		
		# CREAMOS UN NODO DE CONTROL (Padre) 
		var control_node = Node3D.new()
		control_node.name = "ShipControl"
		node3d.add_child(control_node)
		control_node.add_child(model)
		
		# v431: POSICIÓN RAÍZ LIMPIA
		# El control_node y el model arrancan en (0,0,0).
		# El centrado final (solo eje Y para terrestres) se aplica en _setup_enemy_visuals
		# DESPUÉS de que todas las rotaciones/escalas definitivas estén establecidas.
		control_node.position = Vector3.ZERO
		model.position = Vector3.ZERO
		
		# v422.1: BÚSQUEDA PROFUNDA GARANTIZADA DE ANIMACIONES
		# Usamos búsqueda recursiva manual (_find_anim_deep) porque find_children
		# con owned=false puede fallar en escenas GLB instanciadas en Godot 4.
		var anim_player_3d: AnimationPlayer = _find_anim_deep(model)

		# LOG DE DIAGNÓSTICO: árbol completo del GLB (solo para bosses nuevos)
		if entity_type >= 104:
			print("[3D-TREE] Árbol GLB tipo ", entity_type, ":")
			_print_node_tree(model, 0)
			if is_instance_valid(anim_player_3d):
				print("[3D-ANIM-OK] AnimPlayer: '", anim_player_3d.name, "' | Lista (", anim_player_3d.get_animation_list().size(), "): ", anim_player_3d.get_animation_list())
			else:
				print("[3D-ANIM-ERR] ¡NO se encontró AnimationPlayer en GLB tipo ", entity_type, "!")

		_3d_anim_player = anim_player_3d

		if is_instance_valid(anim_player_3d):
			# CRÍTICO: PHYSICS evita freeze en SubViewport (bug Godot 4.6/4.7)
			anim_player_3d.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
			
			# Conectar la señal para la secuencia de múltiples Idles
			if anim_player_3d.is_connected("animation_finished", _on_3d_animation_finished):
				anim_player_3d.disconnect("animation_finished", _on_3d_animation_finished)
			anim_player_3d.connect("animation_finished", _on_3d_animation_finished)

			# Para el Lienzo Único (bosses), reproducir Idle de inmediato al spawnear
			if is_single_world:
				var enemy_cfg_anim = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
				var default_idle_anim = "1" if entity_type >= 105 else "idle"
				var idle_keyword = str(enemy_cfg_anim.get("animIdle", default_idle_anim))
				_play_3d_anim(idle_keyword)

		if anim_player_3d and auto_anim != "":
			var anim_list = anim_player_3d.get_animation_list()
			if anim_list.has(auto_anim):
				anim_player_3d.play(auto_anim)
				print("[3D-ANIM] Reproduciendo animName config: ", auto_anim, " en tipo ", entity_type)
			else:
				print("[3D-ANIM-WARN] Animación '", auto_anim, "' no existe. Disponibles: ", anim_list)
		
		_3d_model = control_node 
		control_node.scale = Vector3(2.0, 2.0, 2.0) 
		model.rotation_degrees = Vector3(0, rot_offset, pitch_offset) # v405: pitch sagital en eje Z local (YXZ: Rz se aplica antes del yaw) 

		# v425.0: Garantizar que la malla tenga normales para el outline invertido de selección
		_ensure_mesh_normals(model)

		# v390.0: Parche de sombreado plano para todos los modelos 3D (naves y enemigos) (evita que se oscurezcan al girar)
		_make_materials_unshaded(model)

		# v380.0: Inyectar partículas de propulsión 3D optimizadas (solo a naves de jugadores)
		if not is_in_group("enemies"):
			_setup_propulsion_particles(control_node)
	
	# 4. Cámara de Perspectiva con iluminación profesional (Sólo si es Viewport local)
	if not is_single_world:
		var cam_pivot = Node3D.new()
		node3d.add_child(cam_pivot)
		var cam = Camera3D.new()
		cam_pivot.add_child(cam)
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 45.0
		cam.position = Vector3(0, 1.3, 3.3)
		cam.look_at(Vector3(0, 0.1, 0))
		
		# LUZ CLAVE (Key Light) - En espacio mundial, siempre desde arriba
		# No es hija de la cámara ni del modelo, así que no rota con ninguno
		var key = DirectionalLight3D.new()
		node3d.add_child(key)
		key.rotation_degrees = Vector3(-65, 35, 0)
		key.light_energy = 1.5
		key.light_color = Color(1.0, 0.92, 0.85)
		key.light_specular = 0.5
		key.shadow_enabled = false
		
		# LUZ DE RELLENO (Fill Light) - En espacio mundial, desde el lado opuesto
		var fill = DirectionalLight3D.new()
		node3d.add_child(fill)
		fill.rotation_degrees = Vector3(25, -135, 0)
		fill.light_energy = 0.6
		fill.light_color = Color(0.7, 0.8, 1.0)
		fill.light_specular = 0.3
		fill.shadow_enabled = false
		
		# 5. Conectar al Sprite2D existente (Transparencia Pro)
		if is_instance_valid(sprite):
			sprite.texture = viewport.get_texture()
			# Compensacion: si la resolucion bajó, agrandamos el sprite para mantener el tamaño real
			var scale_factor = 1024.0 / float(res)
			sprite.scale = Vector2(scale_factor, scale_factor)
		sprite.rotation_degrees = 0
		sprite.flip_v = false 
	
	if is_in_group("player") or is_in_group("remote_players"):
		var sm = get_node_or_null("SpheresManager")
		if sm and not sm.spheres_updated.is_connected(_update_3d_spheres):
			sm.spheres_updated.connect(_update_3d_spheres)
		_update_3d_spheres()
	
	# print("[3D] Visualizacion configurada correctamente.")

func _setup_propulsion_particles(parent: Node3D):
	if is_in_group("enemies"):
		return
	_3d_propulsion = null
	_3d_propulsion_extra = []
	_3d_propulsion_jets = []
	_prop_mesh_mat = null
	_prop_proc_mat = null
	_prop_sparks = null
	_prop_sparks_extra = []
	_prop_spark_mat = null
	_prop_color_tier = _propulsion_color_tier(_get_propulsion_stats_speed())
	
	# 1. Cargar escena VFX orgánica de propulsión (con fallback al sistema anterior si faltase)
	if _vfx_ship_propulsion_scene == null:
		_vfx_ship_propulsion_scene = load("res://VFX/scenes/VFX_Ship_Propulsion.tscn") as PackedScene
	if not _prop_material:
		_prop_material = PropMeshMaterial

	# 2. Determinar la posición según el modelo de nave
	# Si el GLB trae marcador/es "Thruster" (Empty de Blender), la llama sale de ahí.
	# Si no hay marcador, se usa el offset genérico de siempre (sin cambios).
	var anchors: Array = [] # Cada item: {"node": Node3D padre, "pos": Vector3 local}
	for m in _find_thruster_anchors(parent):
		anchors.append({"node": m, "pos": Vector3.ZERO})
	if anchors.is_empty():
		# Colgado de control_node, la nave apunta a +X, por lo que el escape siempre es -X.
		var offset = Vector3(-0.35, 0.0, 0.0) # Acercado significativamente al asset
		if not is_in_group("enemies"):
			match current_ship_id:
				3:
					offset = Vector3(-0.32, 0.0, 0.0)
				4:
					offset = Vector3(-0.35, 0.0, 0.0)
				6:
					offset = Vector3(-0.38, 0.0, 0.0)
				_:
					offset = Vector3(-0.35, 0.0, 0.0)
		anchors.append({"node": parent, "pos": offset})

	# Escala fina según cantidad de toberas de la skin para respetar el tamaño real sin solaparse
	var anchor_count := anchors.size()
	var jet_scale := 1.06 if anchor_count <= 1 else (0.94 if anchor_count == 2 else (0.86 if anchor_count == 3 else 0.76))

	# 3. Material de chispas premium (tier dorado 451+): rayitos dorados hacia ATRÁS (-X)
	_prop_spark_mat = (_prop_material as StandardMaterial3D).duplicate() as StandardMaterial3D
	_prop_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_prop_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_prop_spark_mat.albedo_color = Color(1, 1, 1, 0.0)
	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(0.14, 0.028) * clampf(jet_scale, 0.78, 1.05) # Rayito alargado, no punto redondo
	spark_mesh.material = _prop_spark_mat

	# 4. Instanciar un propulsor orgánico por ancla (1 marcador = 1 llama; sin marcador = genérica de antes)
	var first := true
	if _vfx_ship_propulsion_scene != null:
		for a in anchors:
			var host: Node3D = a["node"]
			var local_pos: Vector3 = a["pos"]
			var jet: Node3D = _vfx_ship_propulsion_scene.instantiate() as Node3D
			jet.name = "VFX_ShipPropulsion" # Protegido contra _apply_material_recursive y excluido de _collect_thrusters
			host.add_child(jet)
			jet.position = local_pos
			jet.set_jet_scale(jet_scale)
			jet.set_tier(_prop_color_tier)
			jet.stop_immediate()
			_3d_propulsion_jets.append(jet)

			var plume: GPUParticles3D = jet.get_plume_particles()
			var sparks := GPUParticles3D.new()
			sparks.name = "ThrusterSparks"
			sparks.amount = 10 # Pocos → más lectura de rayito, menos costo
			sparks.lifetime = 0.12
			sparks.preprocess = 0.12
			sparks.randomness = 1.0
			sparks.local_coords = true
			sparks.visibility_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
			sparks.amount_ratio = 1.0
			sparks.process_material = PropSparkProcMaterial # Precargado, compartido, barato
			sparks.draw_pass_1 = spark_mesh
			sparks.position = local_pos
			sparks.emitting = false
			host.add_child(sparks)
			if first:
				_3d_propulsion = plume
				_prop_sparks = sparks
				first = false
			else:
				if plume:
					_3d_propulsion_extra.append(plume)
				_prop_sparks_extra.append(sparks)
	else:
		# Fallback de emergencia al sistema de partículas clásico
		if not _prop_proc_material:
			_prop_proc_material = PropProcMaterial
		_prop_mesh_mat = (_prop_material as StandardMaterial3D).duplicate() as StandardMaterial3D
		_prop_mesh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_prop_mesh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_prop_mesh_mat.albedo_color = Color(1, 1, 1, 0.0)
		_prop_proc_mat = (_prop_proc_material as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial
		_prop_proc_mat.color_ramp = _get_prop_tier_ramp(_prop_color_tier)
		var prop_mesh = QuadMesh.new()
		prop_mesh.material = _prop_mesh_mat
		prop_mesh.size = Vector2(0.12, 0.12)
		for a in anchors:
			var host: Node3D = a["node"]
			var local_pos: Vector3 = a["pos"]
			var particles = GPUParticles3D.new()
			particles.name = "ThrusterParticles"
			particles.amount = 96
			particles.lifetime = 0.04
			particles.preprocess = 0.04
			particles.local_coords = true
			particles.visibility_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
			particles.amount_ratio = 1.0
			particles.process_material = _prop_proc_mat
			particles.draw_pass_1 = prop_mesh
			host.add_child(particles)
			particles.position = local_pos
			particles.emitting = false
			var sparks := GPUParticles3D.new()
			sparks.name = "ThrusterSparks"
			sparks.amount = 10
			sparks.lifetime = 0.12
			sparks.preprocess = 0.12
			sparks.randomness = 1.0
			sparks.local_coords = true
			sparks.visibility_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
			sparks.amount_ratio = 1.0
			sparks.process_material = PropSparkProcMaterial
			sparks.draw_pass_1 = spark_mesh
			sparks.position = local_pos
			sparks.emitting = false
			host.add_child(sparks)
			if first:
				_3d_propulsion = particles
				_prop_sparks = sparks
				first = false
			else:
				_3d_propulsion_extra.append(particles)
				_prop_sparks_extra.append(sparks)
	_prop_ignition = 0.0

# Tramos de color de propulsión según STATS de velocidad (px/s), NO velocity actual:
# 0-300 celeste fino | 301-350 azul fuerte | 351-400 naranja | 401-450 rojo | 451+ dorada especial
# Los slows/desaceleración no cambian el tier: solo el speed de stats (equip, buffs, nave).
func _propulsion_color_tier(stats_speed: float) -> int:
	if stats_speed <= 300.0:
		return 0
	if stats_speed <= 350.0:
		return 1
	if stats_speed <= 400.0:
		return 2
	if stats_speed <= 450.0:
		return 3
	return 4

# Speed de ficha del personaje/nave (no incluye slows de movimiento).
func _get_propulsion_stats_speed() -> float:
	if "speed" in self:
		return float(get("speed"))
	# Enemigos / NPCs: speed de config
	var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
	if enemy_cfg.has("speed"):
		return float(enemy_cfg.speed)
	# Fallback: speed base del modelo de nave
	if GameConstants.SHIP_MODELS:
		for s in GameConstants.SHIP_MODELS:
			if int(s.get("id", -1)) == int(current_ship_id):
				return float(s.get("speed", 300.0))
	return 300.0

static func _make_prop_ramp(offsets: PackedFloat32Array, colors: PackedColorArray) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex

static func _get_prop_tier_ramp(tier: int) -> GradientTexture1D:
	if _prop_tier_ramps.is_empty():
		# Tier 0 — Celeste (más verde→cian, claramente celeste)
		_prop_tier_ramps.append(_make_prop_ramp(
			PackedFloat32Array([0, 0.15, 0.5, 1]),
			PackedColorArray([
				Color(0.4, 2.8, 3.6, 1.0),
				Color(0.1, 1.6, 2.4, 0.9),
				Color(0.02, 0.5, 1.0, 0.5),
				Color(0, 0, 0, 0),
			])
		))
		# Tier 1 — Azul puro y saturado (301-350)
		_prop_tier_ramps.append(_make_prop_ramp(
			PackedFloat32Array([0, 0.15, 0.5, 1]),
			PackedColorArray([
				Color(0.15, 0.55, 5.8, 1.0),
				Color(0.05, 0.2, 4.6, 0.95),
				Color(0.01, 0.05, 2.2, 0.55),
				Color(0, 0, 0, 0),
			])
		))
		# Tier 2 — Naranja tirando a amarillo (351-400)
		_prop_tier_ramps.append(_make_prop_ramp(
			PackedFloat32Array([0, 0.15, 0.5, 1]),
			PackedColorArray([
				Color(5.2, 3.4, 0.35, 1.0),
				Color(4.2, 1.9, 0.1, 0.95),
				Color(2.0, 0.6, 0.03, 0.55),
				Color(0, 0, 0, 0),
			])
		))
		# Tier 3 — Rojo fuerte e intenso (401-450)
		_prop_tier_ramps.append(_make_prop_ramp(
			PackedFloat32Array([0, 0.15, 0.5, 1]),
			PackedColorArray([
				Color(5.6, 0.45, 0.3, 1.0),
				Color(4.6, 0.12, 0.1, 0.95),
				Color(2.2, 0.03, 0.03, 0.5),
				Color(0, 0, 0, 0),
			])
		))
		# Tier 4 — Dorada PREMIUM (451+): oro puro (poco azul para no blanquear con HDR aditivo)
		_prop_tier_ramps.append(_make_prop_ramp(
			PackedFloat32Array([0, 0.1, 0.28, 0.55, 1]),
			PackedColorArray([
				Color(5.6, 4.0, 0.7, 1.0),
				Color(5.2, 3.1, 0.35, 1.0),
				Color(4.4, 2.3, 0.15, 0.92),
				Color(2.6, 1.3, 0.06, 0.55),
				Color(0, 0, 0, 0),
			])
		))
	tier = clampi(tier, 0, _prop_tier_ramps.size() - 1)
	return _prop_tier_ramps[tier]

func _update_reflect_aura(_delta: float):
	# v260.20: Aura 2D desactivada en favor del sistema de Escudo de Energía 3D
	if _reflect_aura:
		_reflect_aura.visible = false
	return
	
func _on_remote_skill_used(data: Dictionary):
	# v235.38: Filtrar visuales por OBJETIVO (targetId) y no por EMISOR (id)
	# 'targetId' es a quién le llega el efecto. 'id' es quién lo tiró.
	var my_id = entity_id
	var target_id = str(data.get("targetId", ""))
	
	# Si no hay targetId en el paquete, el servidor asume que es un skill de área o auto-target
	# En ese caso comparamos con el 'id' (el emisor)
	var final_match = false
	if target_id != "":
		final_match = (target_id == my_id)
	else:
		final_match = (str(data.get("id")) == my_id)

	if str(data.get("id", "")) == my_id and is_in_group("player") and not bool(data.get("isHotTick", false)):
		var used_skill = str(data.get("skillName", ""))
		var skill_icon = get_action_icon_texture(used_skill)
		if skill_icon != null and has_method("_spawn_damage_text"):
			_spawn_damage_text("", Color.WHITE, skill_icon, true, _norm_action_key(used_skill))

	if final_match:
		var s_name = str(data.get("skillName", ""))
		if s_name == "REFLECT-OMEGA" or s_name == "REFLECT":
			reflect_timer = _get_skill_duration(s_name, data, 3.0)
			print("[SKILL-SYNC] Activando visual de REFLECT para aliado: ", username, " por ", reflect_timer, "s")
		elif s_name == "ESCUDO CELULAR":
			_spawn_shield_cellular_vfx()
			print("[SKILL-SYNC] Activando burst celular de ESCUDO para: ", username)
		elif s_name == "AUTO-REPARACIÓN":
			_spawn_heal_leaves_vfx()
			print("[SKILL-SYNC] Activando hojas de AUTO-REPARACIÓN para: ", username)
		elif s_name == "NANO-REGENERACIÓN":
			if bool(data.get("isHotTick", false)):
				_spawn_heal_pulse_vfx()
			else:
				heal_visual_timer = _get_skill_duration(s_name, data, 5.0)
				print("[SKILL-SYNC] Activando visual de NANO-REGENERACIÓN para: ", username, " por ", heal_visual_timer, "s")
		elif s_name == "REGENERACIÓN ALFA":
			pass
		elif "SMOKE" in s_name or "BOMBA" in s_name or "VIENTO" in s_name or "WIND" in s_name:
			pass # Ignorar visuales locales para bomba de humo y barrera de viento

		elif s_name == "HYPER-DASH":
			var sp_hd = data.get("skillParams", {})
			if typeof(sp_hd) == TYPE_DICTIONARY and sp_hd.has("duration") and is_in_group("player"):
				var srv_dur: float = float(sp_hd.get("duration", 0.0))
				if srv_dur > 50.0:
					srv_dur /= 1000.0
				if srv_dur > 0.05:
					_dash_timer = srv_dur
					set_debuff_timer("hyper_dash", srv_dur)
					if not is_instance_valid(_hyper_vfx_node):
						_spawn_hyper_dash_particles(srv_dur)
		elif s_name == "TURBO-IMPULSO":
			var sp_tb = data.get("skillParams", {})
			if typeof(sp_tb) == TYPE_DICTIONARY and not sp_tb.is_empty() and is_in_group("player"):
				var srv_res = _resolve_turbo_config(sp_tb)
				_turbo_cfg = srv_res
				var srv_tot = float(srv_res.get("totalSec", 4.0))
				set_debuff_timer("turbo", maxf(0.05, srv_tot - _turbo_elapsed))
		elif s_name == "INVULNERABILIDAD":
			invulnerable_timer = _get_skill_duration(s_name, data, 2.0)
			print("[SKILL-SYNC] Activando visual de INVULNERABILIDAD para aliado: ", username, " por ", invulnerable_timer, "s")
		elif bool(data.get("isUltimate", false)):
			var ult_eff = str(data.get("ultEffect", "overload_burst"))
			if ult_eff == "disruptor_pulse":
				shield_visual_timer = max(shield_visual_timer, _get_skill_duration(s_name, data, 4.0))
			elif ult_eff == "fortress_pulse":
				_spawn_shield_burst_vfx()
			elif ult_eff in ["vital_bloom", "purify_sanctuary"]:
				ult_heal_buff_timer = max(ult_heal_buff_timer, _get_skill_duration(s_name, data, 2.5))
			elif ult_eff == "phantom_surge":
				_activate_ult_phantom_vfx(_get_skill_duration(s_name, data, 5.0), false)
			elif ult_eff == "temporal_overclock":
				_activate_ult_overclock_vfx(_get_skill_duration(s_name, data, 4.0))
			elif ult_eff == "overload_burst":
				reflect_timer = max(reflect_timer, 2.0)
	elif bool(data.get("isUltimate", false)):
		var ult_eff_other = str(data.get("ultEffect", ""))
		if ult_eff_other == "disruptor_pulse":
			var ally_ids = data.get("allyDrTargetIds", [])
			if typeof(ally_ids) == TYPE_ARRAY:
				for aid in ally_ids:
					if str(aid) == my_id:
						var s_name_ally = str(data.get("skillName", ""))
						shield_visual_timer = max(shield_visual_timer, _get_skill_duration(s_name_ally, data, 4.0))
						break
		elif ult_eff_other == "fortress_pulse":
			var ally_shield_ids = data.get("allyShieldTargetIds", [])
			if typeof(ally_shield_ids) == TYPE_ARRAY:
				for aid in ally_shield_ids:
					if str(aid) == my_id:
						_spawn_shield_burst_vfx()
						break
		elif ult_eff_other == "phantom_surge":
			var ally_speed_ids = data.get("allySpeedTargetIds", [])
			if typeof(ally_speed_ids) == TYPE_ARRAY:
				for aid in ally_speed_ids:
					if str(aid) == my_id:
						var s_name_ally_ps = str(data.get("skillName", ""))
						_activate_ult_phantom_vfx(_get_skill_duration(s_name_ally_ps, data, 5.0), false)
						break
		if not is_in_group("player"):
			var slow_dur_ms = float(data.get("slowDurationMs", 0.0))
			var slowed_ids = data.get("slowedTargetIds", [])
			if slow_dur_ms > 0.0 and typeof(slowed_ids) == TYPE_ARRAY:
				for sid in slowed_ids:
					if str(sid) == my_id:
						status_effects["slowed"] = true
						set_debuff_timer("slow", slow_dur_ms / 1000.0)
						break

func _update_3d_shield(delta: float):
	if shield_visual_timer > 0: shield_visual_timer -= delta
	if heal_visual_timer > 0: heal_visual_timer -= delta
	if ult_heal_buff_timer > 0: ult_heal_buff_timer -= delta
	_update_ult_heal_buff_indicator(ult_heal_buff_timer > 0.0)
	if ult_phantom_timer > 0: ult_phantom_timer = maxf(0.0, ult_phantom_timer - delta)
	if ult_overclock_timer > 0: ult_overclock_timer = maxf(0.0, ult_overclock_timer - delta)
	if invulnerable_timer > 0: invulnerable_timer -= delta

	# Determinar el tipo de escudo activo prioritario
	var target_type = ""
	var is_in_sd: bool = in_strange_dimension or is_in_strange_dimension or has_meta("strange_dimension_active")
	if (invulnerable_timer > 0 or is_invulnerable) and entity_type != 201 and entity_type != 200 and not is_in_sd:
		target_type = "invulnerable"
	elif reflect_timer > 0:
		target_type = "reflect"
	elif shield_visual_timer > 0:
		target_type = "shield"
	elif heal_visual_timer > 0:
		target_type = "heal"

	# Si cambió el tipo de escudo activo
	if target_type != _active_shield_type:
		# Eliminar el anterior
		if is_instance_valid(_active_shield_vfx):
			var temp_vfx = _active_shield_vfx
			_active_shield_vfx = null
			_dying_shield_vfx = temp_vfx
			var anim = temp_vfx.get_node_or_null("AnimationPlayer")
			if anim and anim.has_animation("end_animation"):
				anim.play("end_animation")
				var tw_shield = temp_vfx.create_tween()
				tw_shield.tween_interval(0.4)
				var self_ref: WeakRef = weakref(self)
				tw_shield.tween_callback(func():
					var ent = self_ref.get_ref()
					if is_instance_valid(ent) and ent._dying_shield_vfx == temp_vfx:
						ent._dying_shield_vfx = null
					if is_instance_valid(temp_vfx):
						VFXSystem.recycle_vfx_to_pool(temp_vfx)
				)
			else:
				if _dying_shield_vfx == temp_vfx:
					_dying_shield_vfx = null
				VFXSystem.recycle_vfx_to_pool(temp_vfx)

		_active_shield_type = target_type

		# Instanciar el nuevo si corresponde desde el pool
		if target_type != "" and is_instance_valid(_3d_model):
			var new_scene = null
			match target_type:
				"invulnerable":
					new_scene = VFXShieldYellowScene
				"reflect":
					new_scene = VFXShieldDemonScene
				"shield":
					new_scene = VFXShieldHexScene
				"heal":
					new_scene = VFXShieldGreenScene

			if new_scene:
				var vfx = VFXSystem.get_vfx_from_pool(new_scene)
				if is_instance_valid(vfx):
					_3d_model.add_child(vfx)
					_active_shield_vfx = vfx
					
					# Configurar escala local relativa al pivote de la nave
					var base_scale = 0.75 if target_type == "reflect" else 0.65
					if target_type == "heal" and _heal_shield_scale != 1.0:
						base_scale *= _heal_shield_scale
						_heal_shield_scale = 1.0
					vfx.scale = Vector3(base_scale, base_scale, base_scale)
					vfx.position = Vector3(0.0, 0.12, 0.0)
					
					# Iniciar animación de entrada
					var anim = vfx.get_node_or_null("AnimationPlayer")
					if anim and anim.has_animation("start_animation"):
						anim.play("start_animation")

func _update_ult_heal_buff_indicator(active: bool) -> void:
	if not active:
		if is_instance_valid(_ult_heal_buff_particles):
			_ult_heal_buff_particles.emitting = false
		return
	if not is_instance_valid(_3d_model):
		return
	if not is_instance_valid(_ult_heal_buff_particles):
		var p := GPUParticles3D.new()
		p.name = "UltHealBuffParticles"
		p.amount = 8
		p.lifetime = 0.85
		p.one_shot = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = Vector3(0.0, 0.15, 0.0)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.albedo_texture = preload("res://VFX/textures/T_VFX_Flare_15.PNG")
		p.material_override = mat
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.62
		pm.direction = Vector3(0.0, 1.0, 0.0)
		pm.spread = 25.0
		pm.initial_velocity_min = 0.35
		pm.initial_velocity_max = 0.75
		pm.gravity = Vector3.ZERO
		pm.scale_min = 0.1
		pm.scale_max = 0.18
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
		grad.colors = PackedColorArray([Color(0.35, 1.5, 0.85, 0.0), Color(0.4, 1.6, 0.95, 0.75), Color(0.25, 1.2, 0.7, 0.35), Color(0.2, 0.9, 0.5, 0.0)])
		var grad_tex := GradientTexture1D.new()
		grad_tex.gradient = grad
		pm.color_ramp = grad_tex
		p.process_material = pm
		var qm := QuadMesh.new()
		qm.size = Vector2(0.45, 0.45)
		p.draw_pass_1 = qm
		_3d_model.add_child(p)
		_ult_heal_buff_particles = p
	_ult_heal_buff_particles.emitting = true

func _activate_ult_phantom_vfx(duration_sec: float, include_area_burst: bool = false) -> void:
	var dur: float = maxf(duration_sec, 0.8)
	ult_phantom_timer = maxf(ult_phantom_timer, dur)
	if not is_instance_valid(_3d_model):
		return
	if not is_instance_valid(_ult_phantom_vfx):
		if _vfx_ult_phantom_scene == null:
			_vfx_ult_phantom_scene = load("res://VFX/scenes/VFX_Ult_PhantomSurge.tscn") as PackedScene
		if _vfx_ult_phantom_scene == null:
			return
		var vfx: Node3D = _vfx_ult_phantom_scene.instantiate() as Node3D
		if not is_instance_valid(vfx):
			return
		vfx.name = "VFX_UltPhantomSurge"
		vfx.scale = Vector3(0.55, 0.55, 0.55)
		vfx.position = Vector3(0.0, 0.08, 0.0)
		_3d_model.add_child(vfx)
		_ult_phantom_vfx = vfx
	if _ult_phantom_vfx.has_method("start_phantom"):
		_ult_phantom_vfx.start_phantom(dur, include_area_burst)

func _activate_ult_overclock_vfx(duration_sec: float) -> void:
	var dur: float = clampf(duration_sec, 1.6, 2.5)
	ult_overclock_timer = maxf(ult_overclock_timer, 1.8)
	var parent_3d: Node3D = accessory_pivot_3d if is_instance_valid(accessory_pivot_3d) else world_root_3d
	if is_instance_valid(parent_3d):
		if not is_instance_valid(_ult_overclock_vfx):
			if _vfx_ult_overclock_scene == null:
				_vfx_ult_overclock_scene = load("res://VFX/scenes/VFX_Ult_TemporalOverclock.tscn") as PackedScene
			if _vfx_ult_overclock_scene != null:
				var vfx: Node3D = _vfx_ult_overclock_scene.instantiate() as Node3D
				if is_instance_valid(vfx):
					var map_node = _get_map_node()
					var cz: float = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
					vfx.name = "VFX_UltTemporalOverclock"
					vfx.scale = Vector3.ONE
					vfx.position = Vector3(0.0, 0.12, 0.0)
					parent_3d.add_child(vfx)
					if vfx.has_method("set_z_correction"):
						vfx.set_z_correction(cz)
					_ult_overclock_vfx = vfx
		if is_instance_valid(_ult_overclock_vfx) and _ult_overclock_vfx.has_method("start_overclock"):
			_ult_overclock_vfx.start_overclock(dur)
	# Pulso visual inmediato sobre las 4 esferas orbitales al reiniciar el 100% de los cooldowns
	for _s3d in _3d_spheres:
		if is_instance_valid(_s3d) and _s3d is Node3D:
			var base_sc: Vector3 = _s3d.get_meta("overclock_base_scale", _s3d.scale)
			if not _s3d.has_meta("overclock_base_scale"):
				_s3d.set_meta("overclock_base_scale", base_sc)
			_s3d.scale = base_sc * 1.48
			var tw_sp: Tween = _s3d.create_tween()
			tw_sp.tween_property(_s3d, "scale", base_sc, 0.42).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _spawn_heal_pulse_vfx() -> void:
	if _vfx_heal_pulse_scene == null:
		_vfx_heal_pulse_scene = load("res://VFX/scenes/VFX_Heal_Pulse.tscn") as PackedScene
	_spawn_one_shot_heal_vfx(_vfx_heal_pulse_scene, "Init", 0.85)

func _spawn_heal_leaves_vfx() -> void:
	if _vfx_heal_leaves_scene == null:
		_vfx_heal_leaves_scene = load("res://VFX/scenes/VFX_Heal_Leaves.tscn") as PackedScene
	_spawn_one_shot_heal_vfx(_vfx_heal_leaves_scene, "Init", 1.05)

func _spawn_shield_burst_vfx() -> void:
	if _vfx_shield_burst_scene == null:
		_vfx_shield_burst_scene = load("res://VFX/scenes/VFX_Shield_Burst.tscn") as PackedScene
	_spawn_one_shot_heal_vfx(_vfx_shield_burst_scene, "Init", 1.12)

func _spawn_shield_cellular_vfx() -> void:
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_shield_cell_ms < 250:
		return
	_last_shield_cell_ms = now_ms
	if _vfx_shield_cellular_scene == null:
		_vfx_shield_cellular_scene = load("res://VFX/scenes/VFX_Shield_Cellular.tscn") as PackedScene
	_spawn_one_shot_heal_vfx(_vfx_shield_cellular_scene, "Init", 0.96)

func _spawn_one_shot_heal_vfx(scene: PackedScene, anim_name: String = "Init", recycle_delay: float = 0.95) -> void:
	if not is_instance_valid(_3d_model) or not scene:
		return
	var vfx = VFXSystem.get_vfx_from_pool(scene)
	if not is_instance_valid(vfx):
		return
	_3d_model.add_child(vfx)
	vfx.scale = Vector3(0.65, 0.65, 0.65)
	vfx.position = Vector3(0.0, 0.12, 0.0)
	var anim = vfx.get_node_or_null("AnimationPlayer")
	if anim and anim.has_animation(anim_name):
		anim.stop()
		anim.play(anim_name)
	for child in vfx.get_children():
		if child is GPUParticles3D:
			child.restart()
			child.emitting = true
	var tw = vfx.create_tween()
	tw.tween_interval(recycle_delay)
	tw.tween_callback(func():
		if is_instance_valid(vfx):
			VFXSystem.recycle_vfx_to_pool(vfx)
	)


# Radio orbital de esferas configurable desde AdminDash (pilotConfig.sphereOrbitRadius).
# MISMA UNIDAD que la mecánica Ataque Orbital (Projectile.gd orbit_radius = 150.0):
# unidades 2D del mundo. La conversión a 3D (scale_factor + correction_z del mapa) se
# hace en el posicionamiento, igual que en los proyectiles orbitales.
# Fallback: 350 (equivale a los 7.0 3D actuales con scale_factor 0.02).
func _get_sphere_orbit_radius() -> float:
	var fallback := 350.0
	if NetworkManager and NetworkManager.server_config:
		var pc: Variant = NetworkManager.server_config.get("pilotConfig", {})
		if typeof(pc) == TYPE_DICTIONARY:
			var v: Variant = pc.get("sphereOrbitRadius", fallback)
			if (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and float(v) > 0.0:
				return float(v)
	return fallback

# Velocidad de rotación de las esferas orbitales (rad/s) configurable desde AdminDash
# (pilotConfig.sphereOrbitSpeed). MISMA UNIDAD que Ataque Orbital (orbit_speed = 2.0).
# Fallback: 1.5 (velocidad total actual del juego: 0.3 + 1.2).
func _get_sphere_orbit_speed() -> float:
	var fallback := 1.5
	if NetworkManager and NetworkManager.server_config:
		var pc: Variant = NetworkManager.server_config.get("pilotConfig", {})
		if typeof(pc) == TYPE_DICTIONARY:
			var v: Variant = pc.get("sphereOrbitSpeed", fallback)
			if (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and float(v) > 0.0:
				return float(v)
	return fallback


func _update_3d_spheres():
	var sm = get_node_or_null("SpheresManager")
	if not sm or not accessory_pivot_3d: return
	
	# v235.90: SISTEMA DE CARGA DIRECTA INFALIBLE (Bypass de todo)
	for s in _3d_spheres:
		if is_instance_valid(s): s.queue_free()
	_3d_spheres = [null, null, null, null]
	
	if is_dead: return
	
	for i in range(4):
		var data = sm.spheres_data[i] if i < sm.spheres_data.size() else null
		var skill = data.get("equipped") if data else null
		# v760.1: La esfera instalada se ve aunque el slot no tenga skill equipada
		var has_sphere = sm.has_installed_sphere(i)
		if not skill and not has_sphere: continue
			
		var color_name = "Amarilla"
		# v760.0: El color 3D lo define la esfera FÍSICA instalada (no el tipo de skill)
		var installed_cn = sm.installed_color_name(data)
		if installed_cn != "":
			color_name = installed_cn
		elif skill:
			var s_type = str(skill.type).to_lower()
			if s_type == "ataque": color_name = "Roja"
			elif s_type == "defensa": color_name = "Azul"
			elif s_type == "curación" or s_type == "curacion": color_name = "Verde"
		
		var s_path = "res://assets/Esferas/3D/Esfera" + color_name + "/Esfera" + color_name + ".glb"
		var s_scene_res = VFXSystem.get_cached_resource(s_path)
			
		if s_scene_res:
			var s_scene = s_scene_res.instantiate()
			_clean_internal_lights(s_scene)
			_setup_sphere_materials_recursive(s_scene, color_name)
			accessory_pivot_3d.add_child(s_scene)
			_3d_spheres[i] = s_scene
			var a = i * (PI/2.0)
			# Mismo patrón que Ataque Orbital: radio en unidades 2D → 3D con scale_factor del mapa
			var map_node = _get_map_node()
			var sf: float = map_node.scale_factor if is_instance_valid(map_node) and "scale_factor" in map_node else 0.02
			var cz: float = map_node.correction_z if is_instance_valid(map_node) and "correction_z" in map_node else 1.41421356
			var r = _get_sphere_orbit_radius() * sf
			s_scene.position = Vector3(cos(a)*r, 0, sin(a)*r * cz)
			s_scene.scale = Vector3(3.0, 3.0, 3.0) 
			
			# print("[FIX] Esfera cargada sin luces extra.")
			
	# Re-aplicar estado de invisibilidad visual a las nuevas esferas si corresponde
	_update_invisibility_visuals(_is_currently_invisible, _is_currently_camouflaged)

func _ensure_flash_material():
	if not _hit_flash_material:
		_hit_flash_material = ShaderMaterial.new()
		_hit_flash_material.shader = HitFlashShader
	if not _hit_flash_material_3d:
		_hit_flash_material_3d = StandardMaterial3D.new()
		_hit_flash_material_3d.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		_hit_flash_material_3d.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
		_hit_flash_material_3d.albedo_color = Color(1, 1, 1, 0.0)
	if is_instance_valid(sprite) and not is_instance_valid(_3d_model):
		sprite.material = _hit_flash_material
	else:
		if is_instance_valid(sprite): sprite.material = null

var _flash_timer: float = 0.0
func _trigger_hit_flash(tint: Color = Color.WHITE):
	if get_node_or_null("/root/SettingsManager"):
		if not SettingsManager.hit_flash_enabled: return
	_flash_timer = 0.15
	_ensure_flash_material()
	if _hit_flash_material:
		_hit_flash_material.set_shader_parameter("flash_color", tint)
	if is_instance_valid(_hit_flash_material_3d):
		_hit_flash_material_3d.albedo_color = Color(tint.r, tint.g, tint.b, 0.0)
	_update_flash_visuals(1.0)

func _trigger_heal_flash():
	_ensure_flash_material()
	var heal_tint = Color(0.35, 1.0, 0.5, 1.0)
	if _hit_flash_material:
		_hit_flash_material.set_shader_parameter("flash_color", heal_tint)
	if is_instance_valid(_hit_flash_material_3d):
		_hit_flash_material_3d.albedo_color = Color(heal_tint.r, heal_tint.g, heal_tint.b, 0.0)
	_flash_timer = 0.28
	_update_flash_visuals(0.85)

func _update_hit_flash(delta):
	if _flash_timer > 0:
		_flash_timer -= delta
		var intensity = clamp(_flash_timer / 0.15, 0.0, 1.0)
		_update_flash_visuals(intensity)
		if _flash_timer <= 0:
			_update_flash_visuals(0.0)

func _update_flash_visuals(p_intensity: float):
	if _hit_flash_material: _hit_flash_material.set_shader_parameter("hit_opacity", p_intensity)
	if is_instance_valid(_3d_model) and _hit_flash_material_3d:
		if p_intensity > 0.01:
			_hit_flash_material_3d.albedo_color.a = p_intensity * 0.4
			var flash_next = _selection_outline_material if is_selected else (_hover_outline_material if is_hovered else null)
			_hit_flash_material_3d.next_pass = flash_next
			_apply_flash_recursive(_3d_model, _hit_flash_material_3d)
		else:
			_restore_default_overlay()

func _apply_flash_recursive(p_node, p_mat):
	if p_node is MeshInstance3D: 
		if not _is_descendant_of_active_shield(p_node):
			p_node.material_overlay = p_mat
	for child in p_node.get_children(): _apply_flash_recursive(child, p_mat)

func _spawn_death_vfx():
	var vfx_script = SpaceExplosionScript
	if not vfx_script: return
	
	var explosion_3d = vfx_script.new()
	var is_single = get_meta("is_single_world", false)
	var current_map = get_tree().get_first_node_in_group("map")
	
	# v311.0: OPTIMIZACIÓN AAA - Instanciación directa en el Lienzo 3D Único del mapa para evitar recrear Viewports/Cámaras
	if is_single and is_instance_valid(current_map) and is_instance_valid(current_map.get("sub_viewport")):
		var s_factor = current_map.scale_factor if is_instance_valid(current_map) else 0.02
		var correction_z = current_map.correction_z if is_instance_valid(current_map) else 1.41421356
		
		# Posicionamiento 3D exacto alineado con la posición 2D de la entidad
		explosion_3d.position.x = global_position.x * s_factor
		explosion_3d.position.z = global_position.y * s_factor * correction_z
		var current_y = world_root_3d.position.y if is_instance_valid(world_root_3d) else 1.0
		explosion_3d.position.y = current_y
		
		current_map.sub_viewport.add_child(explosion_3d)
	else:
		# Fallback: Modo original con SubViewport local dedicado (usado si no hay lienzo global)
		var wrapper = Node2D.new()
		var spawn_pos = global_position
		
		if is_single and is_instance_valid(world_root_3d):
			spawn_pos = _project_3d_pos_to_2d(world_root_3d.global_position)
		
		wrapper.global_position = spawn_pos
		
		var world = get_tree().get_first_node_in_group("world_node")
		if world: world.add_child(wrapper)
		else: get_parent().add_child(wrapper)
		
		var vp = SubViewport.new()
		vp.size = Vector2i(384, 384)
		vp.transparent_bg = true
		
		# Desactivar características costosas que no necesitamos
		vp.positional_shadow_atlas_size = 0
		if "use_hdr_3d" in vp: vp.use_hdr_3d = false
		
		wrapper.add_child(vp)
		
		var view_3d = Node3D.new()
		vp.add_child(view_3d)
		
		var cam = Camera3D.new()
		cam.position = Vector3(0, 0, 10)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 12.0
		view_3d.add_child(cam)
		
		view_3d.add_child(explosion_3d)
		
		var explosion_sprite = Sprite2D.new()
		explosion_sprite.texture = vp.get_texture()
		wrapper.add_child(explosion_sprite)
		
		get_tree().create_timer(2.0).timeout.connect(wrapper.queue_free)

func _update_collision_size():
	if not _collision_shape or not _collision_shape.shape is CircleShape2D: return

	# 1. Radio explícito configurado desde AdminDash o config.json
	var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
	if enemy_cfg.has("hitboxRadius") and float(enemy_cfg.hitboxRadius) > 0:
		_collision_shape.shape.radius = float(enemy_cfg.hitboxRadius)
		print("[COLLIDER] Tipo ", entity_type, " | Radio: ", _collision_shape.shape.radius, " [ADMIN-OVERRIDE]")
		return
	if enemy_cfg.has("colliderRadius") and float(enemy_cfg.colliderRadius) > 0:
		_collision_shape.shape.radius = float(enemy_cfg.colliderRadius)
		print("[COLLIDER] Tipo ", entity_type, " | Radio: ", _collision_shape.shape.radius, " [ADMIN-OVERRIDE]")
		return

	# 2. Si no es enemigo (ej. jugador o nave remota), radio estándar
	if not is_in_group("enemies"):
		_collision_shape.shape.radius = 25.0
		return

	# 3. Cálculo proporcional calibrado según la escala 3D real de la entidad
	var current_scale = 2.0
	if is_instance_valid(_3d_model):
		current_scale = _3d_model.scale.x
	elif enemy_cfg.has("scale"):
		current_scale = float(enemy_cfg.scale)
	elif entity_type >= 101:
		current_scale = 6.0

	var base_radius = 28.0
	if entity_type >= 101:
		# Bosses: radio base moderado (~45px para escala 6.0, ~68px para escala 15.0)
		# Evita colliders gigantes de 175-200px que bloquean toda la pantalla.
		var boss_ratio = current_scale / 6.0
		base_radius = clamp(45.0 + (boss_ratio - 1.0) * 15.0, 35.0, 85.0)
	elif entity_type >= 4:
		# Enemigos pesados (E4 a E15): radio base 32px para escala 2.0
		var mob_ratio = current_scale / 2.0
		base_radius = clamp(32.0 * mob_ratio, 25.0, 60.0)
	else:
		# Enemigos ligeros (E1 a E3): radio base 24px para escala 2.0
		var mob_ratio = current_scale / 2.0
		base_radius = clamp(24.0 * mob_ratio, 18.0, 45.0)

	# Factor de ajuste fino opcional (hitboxAdjustment)
	var default_adj = 1.0
	var adjustment_factor = float(enemy_cfg.get("hitboxAdjustment", default_adj))
	_collision_shape.shape.radius = base_radius * adjustment_factor
	print("[COLLIDER] Tipo ", entity_type, " | Radio: ", snapped(_collision_shape.shape.radius, 0.1), " [AUTO scale=", snapped(current_scale, 0.1), "]")

func _update_burrow_visuals(buried: bool):
	# v400.60: Zambullida Telúrica - el enemigo se oculta totalmente bajo tierra
	if buried:
		# v400.600: Durante el hundimiento el AOI ya avisa isBurrowed=true; no ocultar al
		# instante: dejar que la animación de dive (tween de _burrow_y_offset) se complete.
		if _burrow_diving:
			return
		visible = false
		modulate = Color(1, 1, 1, 0)
		if is_instance_valid(world_root_3d): world_root_3d.visible = false
		if is_instance_valid(sprite): sprite.visible = false
		if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = false
		if is_instance_valid(_vfx_container_2d): _vfx_container_2d.visible = false
	else:
		if _burrow_emerging:
			# La animación de emergencia controla sprite y modulate; solo reactivamos nodos 3D/UI
			visible = true
			if is_instance_valid(world_root_3d): world_root_3d.visible = not is_dead
			if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = not is_dead and _ui_wrapper != null
			return
		visible = true
		modulate = Color(1, 1, 1, 1)
		if is_instance_valid(world_root_3d): world_root_3d.visible = not is_dead
		if is_instance_valid(sprite): sprite.visible = not is_dead
		if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = not is_dead
		if is_instance_valid(_vfx_container_2d): _vfx_container_2d.visible = true

func play_burrow_dive(dive_duration_s: float) -> void:
	# v400.400: El enemigo rompe el suelo y se hunde bajo tierra (inverso del arco del electrón)
	_burrow_emerging = false
	_burrow_diving = true
	var root = world_root_3d
	if is_instance_valid(root):
		root.visible = true
		# v400.700: Congelar la rotación durante el hundimiento: el modelo mantiene la
		# dirección que ya tenía (hacia el objetivo) mientras se hunde, sin girar.
		_burrow_lock_free_rotation = true
		# Hundirse: el plano del suelo (Y=0 del viewport) queda arriba conforme baja el modelo
		var tw := create_tween()
		tw.set_parallel()
		tw.tween_property(self, "_burrow_y_offset", -2.6, dive_duration_s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(root, "scale", Vector3(0.35, 0.35, 0.35), dive_duration_s).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		# Sacudida del sprite 2D para simular el rompimiento del suelo
		if is_instance_valid(sprite):
			tw.tween_method(func(_v): sprite.offset = Vector2(randf_range(-8, 8), randf_range(-8, 8)), 0.0, 1.0, dive_duration_s)
		# v400.600: Al terminar el hundimiento sí ocultar completamente (AOI ya marcó is_burrowed)
		tw.chain().tween_callback(func():
			_burrow_diving = false
			_burrow_lock_free_rotation = false
			if is_burrowed:
				_update_burrow_visuals(true)
		)
	if is_instance_valid(sprite):
		var tw2 := create_tween()
		tw2.set_parallel()
		tw2.tween_property(sprite, "modulate:a", 0.0, dive_duration_s * 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func play_burrow_emerge(emerge_duration_s: float = 0.65) -> void:
	# v400.400: El enemigo sale rompiendo el suelo hacia arriba
	_burrow_emerging = true
	var root = world_root_3d
	var done_cb := func():
		_burrow_emerging = false
	if is_instance_valid(root):
		root.visible = true
		root.scale = Vector3(0.3, 0.3, 0.3)
		self._burrow_y_offset = -1.8
		var tw := create_tween()
		tw.set_parallel()
		tw.tween_property(self, "_burrow_y_offset", 0.0, emerge_duration_s).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(root, "scale", Vector3.ONE, emerge_duration_s).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(done_cb)
	if is_instance_valid(sprite):
		sprite.visible = true
		sprite.modulate = Color(1, 1, 1, 0)
		var tw2 := create_tween()
		tw2.tween_property(sprite, "modulate:a", 1.0, emerge_duration_s * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw2.tween_callback(done_cb)

# ¿Quién puede verme en sigilo? (yo, mi grupo de misión o mi flota)
func _compute_stealth_ally_status() -> bool:
	if is_in_group("player"):
		return true

	# v3.5: Verificar si somos del mismo grupo usando PartyManager (basado en nombres)
	var pm = get_node_or_null("/root/PartyManager")
	if pm and pm.current_party and pm.current_party.has("names"):
		var ent_name_upper = username.to_upper()
		for n in pm.current_party["names"]:
			if str(n).to_upper() == ent_name_upper:
				return true

	# v3.6: Verificar si somos del mismo clan (SOLO si ambos tienen clan válido)
	var local_player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(local_player):
		var my_tag = str(local_player.clan_tag).strip_edges()
		var target_tag = clan_tag.strip_edges()
		if my_tag != "" and target_tag != "" and my_tag == target_tag:
			return true
	return false

# El HUD (barras, números, tag, flota y rol) es hijo de la entidad y hereda su
# modulate de sigilo (tinte cian + alfa 0.3), lo que lo dejaba al 21% de opacidad.
# Para quien SÍ puede ver la nave se neutraliza al 100%; para el resto, oculto.
func _sync_stealth_hud_opacity() -> void:
	if not is_instance_valid(_ui_wrapper):
		return
	if not (_is_currently_invisible or _is_currently_camouflaged):
		return
	if _is_ally:
		var m: Color = modulate
		_ui_wrapper.modulate = Color(
			1.0 / max(m.r, 0.001),
			1.0 / max(m.g, 0.001),
			1.0 / max(m.b, 0.001),
			1.0 / max(m.a, 0.001))
	else:
		_ui_wrapper.modulate = Color(1.0, 1.0, 1.0, 0.0)
	if is_instance_valid(_combat_text_layer):
		_combat_text_layer.modulate = _ui_wrapper.modulate

func _update_invisibility_visuals(invisible: bool, camouflaged: bool = false):
	_is_currently_invisible = invisible
	_is_currently_camouflaged = camouflaged
	_is_ally = _compute_stealth_ally_status()
	var is_ally = _is_ally

	if invisible or camouflaged:
		
		# Nave: Para aliados transparente (0.3), para el resto invisible (0.0) o camuflado (0.3)
		visible = true
		if invisible:
			modulate = Color(0.5, 0.8, 1.0, 0.3) if is_ally else Color(1, 1, 1, 0)
		else: # camouflaged (se ve como holograma para todos)
			modulate = Color(0.5, 0.8, 1.0, 0.3)
		
		if is_instance_valid(sprite): 
			sprite.visible = (is_ally or camouflaged) if not get_meta("is_single_world", false) else false
			sprite.modulate.a = 0.5 if is_ally else (0.3 if camouflaged else 0.0)
			
		if is_instance_valid(world_root_3d):
			world_root_3d.visible = is_ally or camouflaged
			
		if is_instance_valid(_3d_model):
			if is_ally or camouflaged:
				if not _stealth_material:
					_stealth_material = StandardMaterial3D.new()
					_stealth_material.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
					_stealth_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					_stealth_material.albedo_color = Color(0.15, 0.65, 0.95, 0.28) # Holograma de sigilo translúcido cian/azul
				_apply_material_recursive(_3d_model, _stealth_material, false)
			else:
				_apply_material_recursive(_3d_model, null, false)
				
		# También para las esferas de soporte 3D
		for s in _3d_spheres:
			if is_instance_valid(s):
				if is_ally or camouflaged:
					if not _stealth_material:
						_stealth_material = StandardMaterial3D.new()
						_stealth_material.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
						_stealth_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						_stealth_material.albedo_color = Color(0.15, 0.65, 0.95, 0.28)
					_apply_material_recursive(s, _stealth_material, false)
				else:
					_apply_material_recursive(s, null, false)
			
		# HUD y Textos: SOLO para aliados (tag, flota, rol, barras y números a opacidad total)
		if is_instance_valid(name_tag): name_tag.visible = is_ally
		if is_instance_valid(_ui_wrapper):
			_ui_wrapper.visible = is_ally
		_sync_stealth_hud_opacity()
	else:
		# Estado normal
		visible = true
		modulate = Color(1.0, 1.0, 1.0, 1.0)
		
		var is_single = get_meta("is_single_world", false)
		if is_instance_valid(world_root_3d):
			world_root_3d.visible = true
			
		if is_instance_valid(_3d_model):
			_apply_material_recursive(_3d_model, null, false) # Restaurar material original
			
		# Restaurar material original de esferas
		for s in _3d_spheres:
			if is_instance_valid(s):
				_apply_material_recursive(s, null, false)
			
		if is_instance_valid(sprite): 
			sprite.visible = not is_single
			sprite.modulate.a = 1.0
		if is_instance_valid(name_tag): name_tag.visible = true
		if is_instance_valid(_ui_wrapper):
			_ui_wrapper.visible = true
			_ui_wrapper.modulate = Color(1, 1, 1, 1)

func _update_strange_dimension_visuals(active: bool) -> void:
	in_strange_dimension = active
	is_in_strange_dimension = active
	if active:
		set_meta("strange_dimension_active", true)
	elif has_meta("strange_dimension_active"):
		remove_meta("strange_dimension_active")
	
	# Para el jugador local, su pantalla y cámara se manejan con activate_strange_dimension
	if is_in_group("player"):
		if not active:
			if is_instance_valid(_3d_model):
				_apply_material_recursive(_3d_model, null, false)
				_apply_material_recursive(_3d_model, null, true)
			for s in _3d_spheres:
				if is_instance_valid(s):
					_apply_material_recursive(s, null, false)
					_apply_material_recursive(s, null, true)
			_current_applied_overlay = null
			_current_applied_next_pass = null
			_restore_default_overlay()
		return
		
	if active:
		# Fantasma en la gama de los violetas (estilo Stealth pero violeta cósmico)
		# Solo el asset, sin tag ni barra de vida, e ininteractuable
		visible = true
		modulate = Color(0.75, 0.25, 1.0, 0.35)
		
		if is_instance_valid(sprite):
			sprite.visible = true
			sprite.modulate = Color(0.75, 0.25, 1.0, 0.35)
			
		if is_instance_valid(world_root_3d):
			world_root_3d.visible = true
			
		if not _strange_dimension_material:
			_strange_dimension_material = StandardMaterial3D.new()
			_strange_dimension_material.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			_strange_dimension_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_strange_dimension_material.albedo_color = Color(0.68, 0.2, 0.98, 0.28)
			_strange_dimension_material.cull_mode = BaseMaterial3D.CULL_DISABLED
			
		if is_instance_valid(_3d_model):
			_apply_material_recursive(_3d_model, _strange_dimension_material, false)
			_apply_material_recursive(_3d_model, null, true)
			
		for s in _3d_spheres:
			if is_instance_valid(s):
				_apply_material_recursive(s, _strange_dimension_material, false)
				_apply_material_recursive(s, null, true)
				
		# SIN su tag ni vida ni nada, solo el asset
		if is_instance_valid(name_tag): name_tag.visible = false
		if is_instance_valid(_ui_wrapper): _ui_wrapper.visible = false
		
		# Limpiar selección y hover
		is_selected = false
		is_hovered = false
		_current_applied_overlay = null
		_current_applied_next_pass = null
		_apply_overlay_if_needed(null)
		
		# Deshabilitar colisiones para que sea totalmente ininteractuable (físicas, clics, proyectiles)
		for child in get_children():
			if child is CollisionShape2D or child is CollisionPolygon2D:
				child.set_deferred("disabled", true)
	else:
		# Restaurar estado normal
		visible = true
		modulate = Color(1.0, 1.0, 1.0, 1.0)
		
		var is_single = get_meta("is_single_world", false)
		if is_instance_valid(sprite):
			sprite.visible = not is_single
			sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
			
		if is_instance_valid(world_root_3d):
			world_root_3d.visible = true
			
		if is_instance_valid(_3d_model):
			_apply_material_recursive(_3d_model, null, false)
			_apply_material_recursive(_3d_model, null, true)
			
		for s in _3d_spheres:
			if is_instance_valid(s):
				_apply_material_recursive(s, null, false)
				_apply_material_recursive(s, null, true)
				
		_current_applied_overlay = null
		_current_applied_next_pass = null
				
		if is_instance_valid(name_tag): name_tag.visible = true
		if is_instance_valid(_ui_wrapper):
			_ui_wrapper.visible = true
			_ui_wrapper.modulate = Color(1, 1, 1, 1)
			
		for child in get_children():
			if child is CollisionShape2D or child is CollisionPolygon2D:
				child.set_deferred("disabled", false)
				
		_restore_default_overlay()
func _ensure_selection_outline_material() -> void:
	if not _selection_outline_material:
		_selection_outline_material = StandardMaterial3D.new()
		_selection_outline_material.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		_selection_outline_material.cull_mode = BaseMaterial3D.CULL_FRONT
		_selection_outline_material.albedo_color = Color(1.0, 0.85, 0.0, 0.6)
		_selection_outline_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_selection_outline_material.grow = true
		_selection_outline_material.grow_amount = 0.009
		_selection_outline_material.render_priority = 11

func _ensure_hover_outline_material() -> void:
	if not _hover_outline_material:
		_hover_outline_material = StandardMaterial3D.new()
		_hover_outline_material.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		_hover_outline_material.cull_mode = BaseMaterial3D.CULL_FRONT
		_hover_outline_material.albedo_color = Color(0.0, 1.0, 1.0, 0.40) 
		_hover_outline_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hover_outline_material.grow = true
		_hover_outline_material.grow_amount = 0.007
		_hover_outline_material.render_priority = 10

func _apply_overlay_if_needed(p_mat: Material) -> void:
	var current_next = p_mat.next_pass if p_mat else null
	if _current_applied_overlay != p_mat or _current_applied_next_pass != current_next:
		_current_applied_overlay = p_mat
		_current_applied_next_pass = current_next
		_apply_material_recursive(_3d_model, p_mat, true)

func _restore_default_overlay() -> void:
	if not is_instance_valid(_3d_model): return
	if in_strange_dimension and not is_in_group("player"):
		_apply_overlay_if_needed(null)
		return

	# 1. Si hay un flash de daño activo (0.15s), prioridad para el flash
	if _flash_timer > 0.01 and _hit_flash_material_3d:
		if is_selected:
			_ensure_selection_outline_material()
			_hit_flash_material_3d.next_pass = _selection_outline_material
		elif is_hovered:
			_ensure_hover_outline_material()
			_hit_flash_material_3d.next_pass = _hover_outline_material
		else:
			_hit_flash_material_3d.next_pass = null
		_apply_overlay_if_needed(_hit_flash_material_3d)
		return

	# 2. Material de contorno para selección o hover
	var outline_mat: StandardMaterial3D = null
	if is_selected:
		_ensure_selection_outline_material()
		outline_mat = _selection_outline_material
	elif is_hovered:
		_ensure_hover_outline_material()
		outline_mat = _hover_outline_material

	# 3. Detectar estados alterados activos de forma continua
	var is_cc = status_effects.get("stunned", false) or status_effects.get("frozen", false) or status_effects.get("feared", false) or debuffs.has("stun") or debuffs.has("freeze") or debuffs.has("fear")
	var is_poisoned = status_effects.get("poisoned", false) or debuffs.has("poison") or poison_timer > 0.0
	var is_bleeding = status_effects.get("bleeding", false) or debuffs.has("bleed") or bleed_timer > 0.0
	var is_slowed = status_effects.get("slowed", false) or debuffs.has("slow") or slow_timer > 0.0 or (has_method("get") and get("slow_points") != null and float(get("slow_points")) > 1.0)
	var is_provoked = bool(status_effects.get("provoked", false)) or (taunt_target_id != "" and _taunt_local_timer > 0.0)

	var has_state = is_cc or is_poisoned or is_bleeding or is_slowed or is_provoked

	if has_state:
		if not _debuff_overlay_material:
			_debuff_overlay_material = StandardMaterial3D.new()
			_debuff_overlay_material.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			_debuff_overlay_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_debuff_overlay_material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			_debuff_overlay_material.cull_mode = BaseMaterial3D.CULL_BACK
			_debuff_overlay_material.render_priority = 6
			_debuff_overlay_material.emission_enabled = true

		# Micro-pulsación orgánica suave (respiración del debuff)
		var pulse = 0.88 + 0.12 * sin(Time.get_ticks_msec() * 0.007)

		if is_cc:
			var is_fear = status_effects.get("feared", false) or debuffs.has("fear")
			if is_fear:
				_debuff_overlay_material.albedo_color = Color(0.85, 0.18, 0.90, 0.46 * pulse)
				_debuff_overlay_material.emission = Color(0.70, 0.10, 0.80)
			else:
				_debuff_overlay_material.albedo_color = Color(0.20, 0.70, 1.00, 0.48 * pulse)
				_debuff_overlay_material.emission = Color(0.10, 0.50, 0.95)
			_debuff_overlay_material.emission_energy_multiplier = 0.55 * pulse
		elif is_poisoned:
			# Verde tóxico continuo mientras el efecto esté activo
			_debuff_overlay_material.albedo_color = Color(0.12, 0.88, 0.22, 0.46 * pulse)
			_debuff_overlay_material.emission = Color(0.08, 0.78, 0.15)
			_debuff_overlay_material.emission_energy_multiplier = 0.55 * pulse
		elif is_bleeding:
			# Rojo sangre carmesí continuo mientras el efecto esté activo
			_debuff_overlay_material.albedo_color = Color(0.95, 0.10, 0.10, 0.48 * pulse)
			_debuff_overlay_material.emission = Color(0.82, 0.04, 0.04)
			_debuff_overlay_material.emission_energy_multiplier = 0.55 * pulse
		elif is_slowed:
			# Azul gélido continuo mientras el efecto esté activo
			_debuff_overlay_material.albedo_color = Color(0.18, 0.68, 0.98, 0.44 * pulse)
			_debuff_overlay_material.emission = Color(0.08, 0.45, 0.85)
			_debuff_overlay_material.emission_energy_multiplier = 0.50 * pulse
		elif is_provoked:
			# Rojo-anaranjado pulsante de agro mientras esté provocado
			_debuff_overlay_material.albedo_color = Color(1.00, 0.28, 0.08, 0.40 * pulse)
			_debuff_overlay_material.emission = Color(0.95, 0.22, 0.05)
			_debuff_overlay_material.emission_energy_multiplier = 0.50 * pulse

		_debuff_overlay_material.next_pass = outline_mat
		_apply_overlay_if_needed(_debuff_overlay_material)
	elif outline_mat != null:
		outline_mat.next_pass = null
		_apply_overlay_if_needed(outline_mat)
	else:
		_apply_overlay_if_needed(null)

func _update_selection_visuals():
	if not is_instance_valid(_3d_model): return
	_restore_default_overlay()

func _update_hover_visuals(_active: bool):
	if not is_instance_valid(_3d_model): return
	_restore_default_overlay()

func _apply_material_recursive(p_node, p_mat, is_overlay: bool):
	if not is_instance_valid(p_node): return
	if p_node is MeshInstance3D:
		# v311: No interferir con el material de los escudos procedimentales ni del VFX de escudo activo (evita la esfera blanca)
		if p_node.name != "EnergyShield" and not _is_descendant_of_active_shield(p_node):
			# Protección total: si el nodo tiene un ShaderMaterial (como escudos o VFX) y se intenta resetear con null, no destruirlo
			if not (p_mat == null and p_node.material_override is ShaderMaterial):
				if is_overlay: p_node.material_overlay = p_mat
				else: p_node.material_override = p_mat
	for child in p_node.get_children():
		_apply_material_recursive(child, p_mat, is_overlay)

func _is_descendant_of_active_shield(node: Node) -> bool:
	if not is_instance_valid(node): return false
	if (is_instance_valid(_active_shield_vfx) and node == _active_shield_vfx) or (is_instance_valid(_dying_shield_vfx) and node == _dying_shield_vfx):
		return true
	if node.has_meta("pool_scene_path"):
		return true
	var curr = node.get_parent()
	while curr:
		if (is_instance_valid(_active_shield_vfx) and curr == _active_shield_vfx) or (is_instance_valid(_dying_shield_vfx) and curr == _dying_shield_vfx):
			return true
		if curr.has_meta("pool_scene_path"):
			return true
		var c_name = curr.name.to_lower()
		if "shield" in c_name or "vfx_" in c_name:
			return true
		curr = curr.get_parent()
	return false

func _get_skill_duration(s_name: String, data: Dictionary, default_val: float) -> float:
	var dur = default_val
	# 1. Intentar leer del paquete de red
	if data.has("duration"):
		dur = float(data["duration"])
	elif data.has("durationMs"):
		dur = float(data["durationMs"])
	elif data.has("taunt_duration"):
		dur = float(data["taunt_duration"])
	# 2. Intentar leer de las constantes sincronizadas del servidor
	elif GameConstants.SKILLS_DATA.has(s_name):
		var s_data = GameConstants.SKILLS_DATA[s_name]
		if s_data.has("duration"):
			dur = float(s_data["duration"])
		elif s_data.has("durationMs"):
			dur = float(s_data["durationMs"])
		elif s_data.has("taunt_duration"):
			dur = float(s_data["taunt_duration"])
	
	# Normalizar: Si es mayor a 50 asumimos milisegundos y convertimos a segundos
	if dur > 50.0:
		dur = dur / 1000.0
	return dur

func _clean_internal_lights(node: Node):
	if not is_instance_valid(node):
		return
	if node is Light3D or node is CollisionObject3D or node is CollisionShape3D or node is AudioStreamPlayer3D or node is Camera3D:
		# print("[3D-CLEAN] Eliminando nodo no visual del modelo: ", node.name)
		node.queue_free()
		return # Cortar propagación si el nodo padre se elimina
	for child in node.get_children():
		_clean_internal_lights(child)

# v390.0: Recorre las mallas de la nave y hace que sus materiales sean Unshaded
# para que no se oscurezcan al mirar a la izquierda o hacia abajo, igual a las naves 7-12
func _make_materials_unshaded(node: Node):
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if node is MeshInstance3D:
		if node.name != "EnergyShield" and not _is_descendant_of_active_shield(node):
			# 1. Si ya tiene material_override, actualizarlo si es BaseMaterial3D y no tocar surfaces
			if node.material_override:
				if node.material_override is BaseMaterial3D:
					if node.material_override.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
						node.material_override = node.material_override.duplicate()
						node.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						node.material_override.cull_mode = BaseMaterial3D.CULL_BACK
				# Si es ShaderMaterial u otro material personalizado de VFX/escudo, no tocar surfaces de la malla
			elif node.mesh:
				# 2. Modificar directamente los materiales de las superficies de la malla SIN crear Surface Overrides
				# (evita el bug #85817 de Godot de colisión entre material_override y surface_override_material al destruir o cambiar materiales)
				for i in range(node.mesh.get_surface_count()):
					var mat = node.mesh.surface_get_material(i)
					if mat and mat is BaseMaterial3D:
						if mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
							mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
							mat.cull_mode = BaseMaterial3D.CULL_BACK
					elif mat == null:
						var def_mat = StandardMaterial3D.new()
						def_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						def_mat.cull_mode = BaseMaterial3D.CULL_BACK
						node.mesh.surface_set_material(i, def_mat)
	for child in node.get_children():
		_make_materials_unshaded(child)

# v425.0: Salvaguarda dinámica que verifica si la malla tiene vectores normales.
# Si carece de ellos, los genera mediante SurfaceTool para que el outline invertido funcione perfectamente.
func _ensure_mesh_normals(node: Node):
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if node is MeshInstance3D:
		var mesh = node.mesh
		if mesh and mesh is ArrayMesh:
			var needs_regen = false
			for s in range(mesh.get_surface_count()):
				var fmt = mesh.surface_get_format(s)
				if (fmt & Mesh.ARRAY_FORMAT_NORMAL) == 0:
					needs_regen = true
					break
			if needs_regen:
				var new_mesh = ArrayMesh.new()
				for s in range(mesh.get_surface_count()):
					var st = SurfaceTool.new()
					st.create_from(mesh, s)
					st.generate_normals()
					st.commit(new_mesh)
					var mat = node.get_active_material(s)
					if mat == null:
						mat = StandardMaterial3D.new()
						mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					new_mesh.surface_set_material(s, mat)
				node.mesh = new_mesh
	for child in node.get_children():
		_ensure_mesh_normals(child)

func _setup_sphere_materials_recursive(node: Node, color_name: String):
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if node is MeshInstance3D:
		var mat = node.material_override
		if not mat:
			mat = node.get_active_material(0)
		if mat and mat is BaseMaterial3D:
			mat = mat.duplicate()
		else:
			mat = StandardMaterial3D.new()
		node.material_override = mat
		
		var emit_color = Color.WHITE
		match color_name.to_lower():
			"roja": emit_color = Color(1.0, 0.2, 0.2)
			"azul": emit_color = Color(0.2, 0.5, 1.0)
			"verde": emit_color = Color(0.2, 1.0, 0.2)
			"amarilla": emit_color = Color(1.0, 0.9, 0.2)
			
		mat.albedo_color = emit_color
		mat.metallic = 0.8
		mat.roughness = 0.2
		mat.emission_enabled = false
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	for child in node.get_children():
		_setup_sphere_materials_recursive(child, color_name)

# v550.0: Funciones de liberación segura de nodos y raíces 3D para evitar errores de GLES3
# (material_storage.cpp: material_casts_shadows: Parameter "material" is null)
static func _disable_shadows_and_materials_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.material_override = null
		node.material_overlay = null
	if node is MeshInstance3D:
		var sc = node.get_surface_override_material_count()
		for i in range(sc):
			node.set_surface_override_material(i, null)
	for child in node.get_children():
		_disable_shadows_and_materials_recursive(child)

static func _safe_free_3d_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is Node3D:
		node.visible = false
		_disable_shadows_and_materials_recursive(node)
	var p = node.get_parent()
	if is_instance_valid(p):
		p.remove_child(node)
	node.queue_free()

func _safe_free_world_root_3d() -> void:
	if is_instance_valid(world_root_3d):
		world_root_3d.visible = false
		_disable_shadows_and_materials_recursive(world_root_3d)
		var p = world_root_3d.get_parent()
		if is_instance_valid(p):
			p.remove_child(world_root_3d)
		world_root_3d.queue_free()
		world_root_3d = null

static var _wreckage_ring_mat: StandardMaterial3D = null
static var _wreckage_bar_mat: StandardMaterial3D = null

static func _get_wreckage_ring_mat() -> StandardMaterial3D:
	if _wreckage_ring_mat == null:
		_wreckage_ring_mat = StandardMaterial3D.new()
		_wreckage_ring_mat.albedo_color = Color(0.35, 0.32, 0.3)
		_wreckage_ring_mat.metallic = 0.6
		_wreckage_ring_mat.roughness = 0.7
		_wreckage_ring_mat.emission_enabled = true
		_wreckage_ring_mat.emission = Color(0.02, 0.01, 0.03)
	return _wreckage_ring_mat

static func _get_wreckage_bar_mat() -> StandardMaterial3D:
	if _wreckage_bar_mat == null:
		_wreckage_bar_mat = StandardMaterial3D.new()
		_wreckage_bar_mat.albedo_color = Color(0.4, 0.38, 0.35)
		_wreckage_bar_mat.metallic = 0.5
		_wreckage_bar_mat.roughness = 0.8
		_wreckage_bar_mat.emission_enabled = true
		_wreckage_bar_mat.emission = Color(0.02, 0.01, 0.02)
	return _wreckage_bar_mat

func set_taunt_target(target_socket_id: String, duration_sec: float = 4.0) -> void:
	if target_socket_id == "" or is_dead:
		taunt_target_id = ""
		_taunt_local_timer = 0.0
		_clear_taunt_link_vfx()
		return
	taunt_target_id = target_socket_id
	_taunt_local_timer = maxf(0.2, duration_sec)
	if not status_effects.has("provoked"):
		status_effects["provoked"] = true

func _clear_taunt_link_vfx() -> void:
	if is_instance_valid(_taunt_link_vfx):
		_taunt_link_vfx.queue_free()
	_taunt_link_vfx = null

func _resolve_taunt_target_node(target_id: String) -> Node2D:
	if target_id == "":
		return null
	var w: Node = get_tree().get_first_node_in_group("world_node")
	if is_instance_valid(w):
		var em_node = w.get("entity_manager")
		if is_instance_valid(em_node) and em_node.has_method("resolve_player_node_by_id"):
			return em_node.call("resolve_player_node_by_id", target_id) as Node2D
	var lp: Node = get_tree().get_first_node_in_group("player")
	if is_instance_valid(lp) and lp is Node2D:
		var local_id: String = str(NetworkManager.my_socket_id) if NetworkManager else ""
		var lp_eid: String = str(lp.get("entity_id")) if lp.get("entity_id") != null else ""
		if target_id == local_id or (lp_eid != "" and target_id == lp_eid):
			return lp as Node2D
	for rp in get_tree().get_nodes_in_group("remote_players"):
		if is_instance_valid(rp) and rp is Node2D:
			var rp_eid: String = str(rp.get("entity_id")) if rp.get("entity_id") != null else ""
			if rp_eid == target_id:
				return rp as Node2D
	return null

func _update_taunt_link_vfx(delta: float) -> void:
	if _taunt_local_timer > 0.0:
		_taunt_local_timer = maxf(0.0, _taunt_local_timer - delta)
	var is_pooled_flag: bool = bool(get_meta("is_pooled", false))
	var provoked_flag: bool = bool(status_effects.get("provoked", false))
	var active: bool = (not is_dead) and (not is_pooled_flag) and visible and taunt_target_id != "" and (provoked_flag or _taunt_local_timer > 0.0)
	if not active:
		if _taunt_local_timer <= 0.0 and not provoked_flag:
			taunt_target_id = ""
		if is_instance_valid(_taunt_link_vfx):
			_clear_taunt_link_vfx()
		return

	var map_node = get_tree().get_first_node_in_group("map")
	var sub_vp = map_node.sub_viewport if is_instance_valid(map_node) and map_node.get("sub_viewport") != null else null
	if not is_instance_valid(sub_vp):
		return

	if not is_instance_valid(_taunt_link_vfx):
		var script_res = load("res://VFX/scripts/procedural/TauntLinkVFX.gd")
		if script_res:
			_taunt_link_vfx = script_res.new()
			sub_vp.add_child(_taunt_link_vfx)

	if not is_instance_valid(_taunt_link_vfx):
		return

	var sf: float = float(map_node.scale_factor) if "scale_factor" in map_node else 0.02
	var cz: float = float(map_node.correction_z) if "correction_z" in map_node else 1.41421356
	var enemy_pos_3d: Vector3 = Vector3(global_position.x * sf, 1.15, global_position.y * sf * cz)
	if is_instance_valid(world_root_3d):
		enemy_pos_3d = world_root_3d.global_position

	var target_node: Node2D = _resolve_taunt_target_node(taunt_target_id)
	var target_dead: bool = false
	if is_instance_valid(target_node) and target_node.get("is_dead") != null:
		target_dead = bool(target_node.get("is_dead"))
	var has_target: bool = is_instance_valid(target_node) and target_node.visible and (not target_dead)
	var target_pos_3d: Vector3 = enemy_pos_3d
	if has_target:
		target_pos_3d = Vector3(target_node.global_position.x * sf, enemy_pos_3d.y, target_node.global_position.y * sf * cz)
		var target_root = target_node.get("world_root_3d")
		if target_root is Node3D and is_instance_valid(target_root):
			target_pos_3d = (target_root as Node3D).global_position

	var r_scale: float = 1.0
	if has_meta("is_boss") and bool(get_meta("is_boss")):
		r_scale = 1.65
	if _taunt_link_vfx.has_method("update_link"):
		_taunt_link_vfx.call("update_link", enemy_pos_3d, target_pos_3d, delta, has_target, r_scale)

func _exit_tree():
	ult_heal_buff_timer = 0.0
	_ult_heal_buff_particles = null
	ult_phantom_timer = 0.0
	_ult_phantom_vfx = null
	ult_overclock_timer = 0.0
	_ult_overclock_vfx = null
	_clear_taunt_link_vfx()
	_safe_free_world_root_3d()

func deactivate_for_pooling():
	taunt_target_id = ""
	_taunt_local_timer = 0.0
	_clear_taunt_link_vfx()
	if has_method("_clear_cast_visual"):
		call("_clear_cast_visual")
	invalidate_map_cache()
	set_meta("is_pooled", true)
	visible = false
	set_process(false)
	set_physics_process(false)
	# v416.1: Desactivar todas las formas de colisión 2D (incluye CollisionPolygon2D)
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", true)
	if is_instance_valid(_ui_wrapper):
		_ui_wrapper.visible = false
		_ui_wrapper.queue_redraw()
	if is_instance_valid(_combat_text_layer):
		_combat_text_layer.visible = false
		for child in _combat_text_layer.get_children().duplicate():
			if is_instance_valid(child) and child.has_method("_recycle"):
				child._recycle()
	if is_instance_valid(name_tag):
		name_tag.visible = false
		name_tag.text = ""
	_clear_vulnerability_visual()
	vulnerability_timer = 0.0
	vulnerability_mult = 1.0
	ult_heal_buff_timer = 0.0
	_ult_heal_buff_particles = null
	ult_phantom_timer = 0.0
	_ult_phantom_vfx = null
	ult_overclock_timer = 0.0
	_ult_overclock_vfx = null
	_safe_free_world_root_3d()
	_3d_model = null
	accessory_pivot_3d = null
		
	# Mover fuera de pantalla para no interferir en proyecciones ni detecciones
	global_position = Vector2(-999999, -999999)
	target_position = Vector2(-999999, -999999)
	username = ""
	_last_rendered_username = ""
	_last_rendered_hp = -1.0
	_last_rendered_shield = -1.0
	_last_rendered_max_hp = -1.0
	_last_rendered_max_shield = -1.0
	entity_type = 1
	raw_entity_type = "1"
		
	# v410.6: Limpieza radical de variables en el pool para evitar corrupción de datos (vida 10/3000, invisible, celeste, etc.)
	_has_synced_stats = false
	current_hp = 0.0
	max_hp = 0.0
	current_shield = 0.0
	max_shield = 0.0
	_display_hp = 0.0
	_display_shield = 0.0
	
	status_effects = {}
	_poly_authoritative = false
	debuffs = {}
	
	_is_currently_invisible = false
	_is_currently_camouflaged = false
	_is_ally = false
	_clear_temp_speed_buffs()
	is_dead = false
	is_rage = false
	pvp_status = false
	
	reflect_timer = 0.0
	shield_visual_timer = 0.0
	heal_visual_timer = 0.0
	invulnerable_timer = 0.0
	is_invulnerable = false
	is_hovered = false
	is_selected = false
	_active_shield_type = ""
	
	# Limpieza de overrides de material en el modelo 3D y destrucción del cubo de polimorfia
	if is_instance_valid(_3d_model):
		_apply_material_recursive(_3d_model, null, false)
		_apply_material_recursive(_3d_model, null, true)
		var poly_cube = _3d_model.get_node_or_null("PolymorphCube")
		if is_instance_valid(poly_cube):
			poly_cube.queue_free()
		for child in _3d_model.get_children():
			if child.name != "PolymorphCube":
				child.visible = true
				
	# Restaurar colores del Canvas 2D
	modulate = Color.WHITE
	if is_instance_valid(sprite):
		sprite.modulate = Color.WHITE
	if is_instance_valid(_ui_wrapper):
		_ui_wrapper.modulate = Color(1, 1, 1, 1)
	if is_instance_valid(_combat_text_layer):
		_combat_text_layer.modulate = Color(1, 1, 1, 1)

func activate_from_pool():
	invalidate_map_cache()
	set_meta("is_pooled", false)
	_has_synced_stats = false
	_clear_temp_speed_buffs()
	is_dead = false
	visible = false # Comienza invisible hasta recibir coordenadas válidas y update_stats
	set_process(true)
	set_physics_process(true)
	# v416.1: Reactivar todas las formas de colisión 2D (incluye CollisionPolygon2D)
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", false)
	if is_instance_valid(_ui_wrapper):
		_ui_wrapper.visible = false
	if is_instance_valid(name_tag):
		name_tag.visible = false
	if is_instance_valid(world_root_3d):
		world_root_3d.visible = false
	rebuild_3d_layout()

# v306.4: Reconstruir visuales 3D al cambiar de mapa para re-ubicarse en el nuevo Viewport global
func rebuild_3d_layout():
	if get_meta("is_pooled", false) == true:
		return
	invalidate_map_cache()
	if is_in_group("enemies"):
		_setup_enemy_visuals()
	else:
		_setup_ship_visuals()
	_update_3d_root_sync()

func _spawn_wreckage_marker():
	_clear_wreckage_marker()
	var world = get_tree().get_first_node_in_group("world_node")
	if not is_instance_valid(world) or not is_instance_valid(world.entities_node): return
	
	var marker = Node2D.new()
	marker.name = "Wreckage_" + str(entity_id)
	marker.global_position = global_position
	world.entities_node.add_child(marker)
	
	var is_single = get_meta("is_single_world", false)
	var drawing = null
	if not is_single:
		drawing = Node2D.new()
		drawing.name = "Visual"
		drawing.set_script(WreckageDrawingScript)
		marker.add_child(drawing)
	
	# v301.5: Etiqueta del piloto naufragado usando Label nativo (más robusto y visible)
	var text_val = ""
	if clan_tag.strip_edges() != "":
		text_val = "[" + clan_tag.strip_edges() + "] " + username
	else:
		text_val = username
	if text_val.strip_edges() == "":
		text_val = "Naufrago"
	
	var label = Label.new()
	label.name = "WreckageLabel"
	label.text = text_val
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	label.position = Vector2(-150, -55) # Centrado horizontal de 300px
	label.custom_minimum_size = Vector2(300, 20)
	label.z_index = 10
	
	# Estilos visuales del Label
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_font_size_override("font_size", 13)
	label.modulate = Color(0.9, 0.9, 0.9, 0.85)
	
	# En single world 3D: crear wreckage 3D en el viewport compartido para que no flote
	var current_map = get_tree().get_first_node_in_group("map")
	if get_meta("is_single_world", false) and is_instance_valid(current_map) and is_instance_valid(current_map.get("sub_viewport")):
		var s_factor = current_map.scale_factor if "scale_factor" in current_map else 0.02
		var c_z = current_map.correction_z if "correction_z" in current_map else 1.41421356
		
		var current_y = world_root_3d.position.y if is_instance_valid(world_root_3d) else 1.0
		var wreckage_3d = Node3D.new()
		wreckage_3d.name = "Wreckage3D_" + str(entity_id)
		wreckage_3d.position.x = global_position.x * s_factor
		wreckage_3d.position.z = global_position.y * s_factor * c_z
		wreckage_3d.position.y = current_y
		current_map.sub_viewport.add_child(wreckage_3d)
		
		# Crear tracker estático precompilado (sin compilación dinámica para evitar micro-stutter)
		var cam3d_ref = current_map.camera_3d if "camera_3d" in current_map else null
		var sub_vp_ref = current_map.sub_viewport
		var tracker = Node2D.new()
		tracker.name = "LabelTracker"
		tracker.set_script(WreckageLabelTrackerScript)
		tracker.set_meta("t", wreckage_3d)
		tracker.set_meta("cam", cam3d_ref)
		tracker.set_meta("sub_vp", sub_vp_ref)
		tracker.set_meta("map", current_map)
		
		# Agregar tracker al marcador y sincronizar posición de inmediato para el Frame 0
		marker.add_child(tracker)
		if tracker.has_method("_update_position"):
			tracker._update_position()
		tracker.add_child(label)
		label.position = Vector2(-150, -55) # offset local sobre el marcador de muerte y centrado
		
		# Ocultar el dibujo 2D en single world si existiera
		if is_instance_valid(drawing): drawing.visible = false
		
		# Anillo metálico roto (restos de la nave)
		var ring = MeshInstance3D.new()
		var torus = TorusMesh.new()
		torus.inner_radius = 0.3
		torus.outer_radius = 0.5
		torus.rings = 12
		torus.ring_segments = 6
		ring.mesh = torus
		ring.rotation_degrees = Vector3(-90, 0, 0)
		ring.material_override = _get_wreckage_ring_mat()
		wreckage_3d.add_child(ring)
		
		# Cruz de escombros (X sobre el anillo)
		for cross_i in range(2):
			var bar = MeshInstance3D.new()
			var box = BoxMesh.new()
			box.size = Vector3(0.8, 0.03, 0.06)
			bar.mesh = box
			bar.rotation_degrees = Vector3(-90, 0, 45.0 if cross_i == 0 else -45.0)
			bar.material_override = _get_wreckage_bar_mat()
			wreckage_3d.add_child(bar)
		
		# Pequeña luz naranja para resaltar el naufragio
		var light = OmniLight3D.new()
		light.position = Vector3(0, 0.3, 0)
		light.light_color = Color(1.0, 0.45, 0.1)
		light.light_energy = 0.5
		light.omni_range = 2.0
		wreckage_3d.add_child(light)
		
		# Guardar referencia para limpieza
		marker.set_meta("wreckage_3d", wreckage_3d)
	else:
		marker.add_child(label)
	
	# Si es un enemigo, el marcador de naufragio dura solo 10000 ms para evitar polución visual
	if is_in_group("enemies"):
		var tw = marker.create_tween()
		tw.tween_property(marker, "modulate:a", 0.0, 0.2).set_delay(9.8)
		var self_ref: WeakRef = weakref(self)
		tw.finished.connect(func():
			# Limpiar el wreckage 3D también
			if marker.has_meta("wreckage_3d"):
				var w3d = marker.get_meta("wreckage_3d")
				if is_instance_valid(w3d):
					var ent_w = self_ref.get_ref()
					if is_instance_valid(ent_w):
						ent_w._safe_free_3d_node(w3d)
					else:
						w3d.queue_free()
			marker.queue_free()
			# v416.1: Liberar el asset del cuerpo junto con el marcador para que no
			# quede invisible ocupando el mundo 3D. Solo si el enemigo sigue muerto
			# (pooled); si ya respawnó, no tocar el body que está en uso.
			var ent = self_ref.get_ref()
			if is_instance_valid(ent) and ent.is_in_group("enemies") and ent.get_meta("is_pooled", false):
				ent._safe_free_world_root_3d()
				ent._3d_model = null
				ent._3d_propulsion = null
				ent._3d_propulsion_extra = []
				ent._3d_propulsion_jets = []
				ent._prop_mesh_mat = null
				ent._prop_proc_mat = null
				ent._prop_sparks = null
				ent._prop_sparks_extra = []
				ent._prop_spark_mat = null
				ent._prop_color_tier = -1
				ent._prop_ignition = 0.0
				accessory_pivot_3d = null
		)

func _clear_wreckage_marker():
	var world = get_tree().get_first_node_in_group("world_node")
	if is_instance_valid(world) and is_instance_valid(world.entities_node):
		var marker = world.entities_node.get_node_or_null("Wreckage_" + str(entity_id))
		if is_instance_valid(marker):
			if marker.has_meta("wreckage_3d"):
				var w3d = marker.get_meta("wreckage_3d")
				if is_instance_valid(w3d): _safe_free_3d_node(w3d)
			marker.queue_free()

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

# ==============================================================================
# AURAS DE COLOR Y WATER ORB (Delegadas en EntityMechanicsVFX)
# ==============================================================================
func apply_color_aura(color_name: String):
	if _mechanics_vfx: _mechanics_vfx.apply_color_aura(color_name)

func remove_color_aura():
	if _mechanics_vfx: _mechanics_vfx.remove_color_aura()

func _setup_water_orb_3d():
	if _mechanics_vfx: _mechanics_vfx.setup_water_orb_3d()

func _project_3d_pos_to_2d(pos_3d: Vector3) -> Vector2:
	var current_map = _get_map_node()
	if is_instance_valid(current_map) and is_instance_valid(_cached_camera_3d):
		var cam3d = _cached_camera_3d
		var sub_vp = _cached_sub_viewport
		if is_instance_valid(sub_vp) and sub_vp.size.x > 0 and sub_vp.size.y > 0:
			if not cam3d.is_position_behind(pos_3d):
				var sv_pixel = cam3d.unproject_position(pos_3d)
				var container = current_map.viewport_container
				if is_instance_valid(container):
					sv_pixel *= Vector2(container.size) / Vector2(sub_vp.size)
					# v1001.0: unidades locales del contenedor -> unidades de contenido
					sv_pixel = container.global_position + sv_pixel * Vector2(container.scale)
				else:
					var main_size = Vector2(get_viewport().get_visible_rect().size)
					sv_pixel *= main_size / Vector2(sub_vp.size)
				return get_viewport().get_canvas_transform().affine_inverse() * sv_pixel
	return global_position

# ─────────────────────────────────────────────────────────────────────────────
# HELPERS DE ANIMACIÓN Y MODELOS 3D
# ─────────────────────────────────────────────────────────────────────────────

## v432: Centrado completo (X, Y, Z) del modelo en el origen del control_node.
## El AABB se calcula en el espacio del control_node (acumulando transforms incluyendo
## la rotación del modelo). Para terrestres: pies en Y=0, centro XZ en el origen del collider.
## Para flotantes: centro XYZ en el origen.
## IMPORTANTE: Esta función se llama DESPUÉS de aplicar rotaciones y escalas definitivas.
func _apply_vertical_ground_correction(control_node: Node3D, model: Node3D) -> void:
	if not is_instance_valid(control_node) or not is_instance_valid(model):
		return
	
	# Restablecer posición del modelo al origen antes de calcular el AABB
	model.position = Vector3.ZERO
	
	var enemy_cfg = GameConstants.ENEMY_MODELS.get(raw_entity_type, GameConstants.ENEMY_MODELS.get(str(entity_type), {}))
	var can_float = bool(enemy_cfg.get("canFloat", true)) if is_in_group("enemies") else true
	
	# Calcular AABB en el espacio del control_node (incluye rotación del model, excluye escala del control_node)
	var total_aabb = AABB()
	var has_mesh = false
	
	for mesh in model.find_children("*", "MeshInstance3D", true):
		if not is_instance_valid(mesh) or not mesh.visible:
			continue
		var raw_aabb = mesh.get_aabb()
		if raw_aabb.size.length_squared() < 0.0001:
			continue
		# Acumular transform desde el mesh hasta control_node (incluye model.rotation)
		var rel_xform = Transform3D.IDENTITY
		var curr = mesh
		while is_instance_valid(curr) and curr != control_node:
			rel_xform = curr.transform * rel_xform
			curr = curr.get_parent()
		var mesh_in_ctrl = rel_xform * raw_aabb
		if not has_mesh:
			total_aabb = mesh_in_ctrl
			has_mesh = true
		else:
			total_aabb = total_aabb.merge(mesh_in_ctrl)
	
	if not has_mesh:
		# Sin mallas encontradas: dejar en origen
		print("[CENTER-WARN] Tipo ", entity_type, " | No se encontraron mallas válidas para centrar.")
		return
	
	control_node.set_meta("model_aabb_size", total_aabb.size)
	var center = total_aabb.get_center()
	
	# Centrado horizontal: el centro XZ del modelo queda en el origen del collider 2D
	model.position.x = -center.x
	model.position.z = -center.z
	
	# Corrección Y: ajustar según si es terrestre o flotante
	if not can_float:
		# Terrestre: los pies deben estar en Y=0 (sobre el suelo)
		# AABB.position.y = borde inferior del AABB
		model.position.y = -total_aabb.position.y
		print("[CENTER-3D] Tipo ", entity_type, " | center=(", snapped(center.x,0.01), ",", snapped(center.y,0.01), ",", snapped(center.z,0.01), ") | AABB.size=(", snapped(total_aabb.size.x,0.01), ",", snapped(total_aabb.size.y,0.01), ",", snapped(total_aabb.size.z,0.01), ") | model.pos=", snapped(model.position.x,0.01), ",", snapped(model.position.y,0.01), ",", snapped(model.position.z,0.01))
	else:
		# Flotante: centrado también en Y
		model.position.y = -center.y


## DEPRECATED v431: Usar _apply_vertical_ground_correction en su lugar.
## Se mantiene por compatibilidad con _setup_ship_visuals.
func _align_model_center(control_node: Node3D, model: Node3D) -> void:
	_apply_vertical_ground_correction(control_node, model)

## Búsqueda recursiva profunda de AnimationPlayer en un árbol de nodos GLB.
## Necesario porque Tripo/Meshy anidan el AnimationPlayer varios niveles adentro.
func _find_anim_deep(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var result = _find_anim_deep(child)
		if result:
			return result
	return null

## Puntos de propulsión por nave: busca Node3D llamados "Thruster" (o que empiecen
## con eso: "ThrusterL", "Thruster2"...) dentro del GLB instanciado. Se ponen en
## Blender como Empty sin rotación en la tobera y se exportan con el .glb.
## Búsqueda manual como _find_anim_deep porque find_children falla en GLBs instanciados.
## Si no hay ninguno, se devuelve vacío y se usa el offset genérico de siempre.
func _find_thruster_anchors(root: Node) -> Array:
	var out: Array = []
	_collect_thrusters(root, out)
	return out

func _collect_thrusters(n: Node, out: Array) -> void:
	if n is Node3D:
		var nm := String(n.name)
		if (nm == "Thruster" or nm.begins_with("Thruster")) and not "Particles" in nm and not "Sparks" in nm:
			out.append(n)
	for c in n.get_children():
		_collect_thrusters(c, out)

## Imprime el árbol de nodos con su tipo para diagnóstico de GLBs.
func _print_node_tree(node: Node, depth: int) -> void:
	var indent = "  ".repeat(depth)
	print(indent, "- [", node.get_class(), "] ", node.name)
	for child in node.get_children():
		_print_node_tree(child, depth + 1)

## Callback para secuenciar múltiples animaciones idle separadas por comas.
func _on_3d_animation_finished(_anim_name: String) -> void:
	if not is_instance_valid(_3d_anim_player):
		return
	if _idle_anims_list.size() > 1:
		# Medir velocidad actual
		var vel_len = velocity.length()
		var current_pos = global_position
		if _last_position_for_anim != Vector2.ZERO:
			var dist = _last_position_for_anim.distance_to(current_pos)
			var delta_time = get_process_delta_time()
			if delta_time > 0.0 and dist < 1000.0:
				vel_len = dist / delta_time
		
		# Si seguimos en reposo y sin disparar, avanzar al siguiente idle de la lista
		if not get_meta("is_firing", false) and vel_len < 15.0:
			_current_idle_idx = (_current_idle_idx + 1) % _idle_anims_list.size()
			var next_anim = _idle_anims_list[_current_idle_idx].strip_edges()
			_play_3d_anim(next_anim)

## v1000.6: Bloqueo dinámico de avance contra elevaciones del Terrain3D para enemigos (muro infranqueable)
## Replica exactamente la dinámica del Player (_prevent_terrain_mountain_crossing):
## - Muestreo dinámico de altura y gradiente con umbral configurable
## - Expulsión cuesta abajo si queda sobre cota alta (cur_h >= threshold)
## - Sondeo frontal multi-punto (centro, ala izquierda, ala derecha, y avance)
## - Deslizamiento tangencial (slide) a lo largo de la ladera montañosa
## - Deslizamiento ortogonal independiente (X / Y)
## - Bloqueo total si la montaña es perpendicular o infranqueable
func _prevent_terrain_mountain_crossing_enemy(_delta: float = -1.0) -> void:
	var map_node = null
	var p_node = get_parent()
	if is_instance_valid(p_node) and "current_map_node" in p_node and is_instance_valid(p_node.current_map_node):
		map_node = p_node.current_map_node
	else:
		map_node = _get_map_node()
		
	if not is_instance_valid(map_node) or not map_node.has_method("get_terrain_height_at_pos"):
		return
		
	# Lectura dinámica del umbral idéntica a Player.gd
	var threshold = 0.8
	if "terrain_collision_height_threshold" in map_node and map_node.terrain_collision_height_threshold > 0.0:
		threshold = float(map_node.terrain_collision_height_threshold)
	elif "max_ship_terrain_height" in map_node and map_node.max_ship_terrain_height > 0.0:
		threshold = float(map_node.max_ship_terrain_height)
	elif "terrain_height_threshold" in map_node and map_node.terrain_height_threshold > 0.0:
		threshold = float(map_node.terrain_height_threshold)
		
	if GameConstants and "GAME_CONFIG" in GameConstants and GameConstants.GAME_CONFIG is Dictionary:
		if GameConstants.GAME_CONFIG.has("terrainHeightThreshold"):
			threshold = float(GameConstants.GAME_CONFIG.terrainHeightThreshold)
		elif GameConstants.GAME_CONFIG.has("maxTerrainHeight"):
			threshold = float(GameConstants.GAME_CONFIG.maxTerrainHeight)
			
	var cur_h = map_node.get_terrain_height_at_pos(global_position)
	var step = 16.0
	var h_px = map_node.get_terrain_height_at_pos(global_position + Vector2(step, 0))
	var h_nx = map_node.get_terrain_height_at_pos(global_position + Vector2(-step, 0))
	var h_py = map_node.get_terrain_height_at_pos(global_position + Vector2(0, step))
	var h_ny = map_node.get_terrain_height_at_pos(global_position + Vector2(0, -step))
	var grad = Vector2(h_px - h_nx, h_py - h_ny) # Vector gradiente que apunta hacia la cima de la montaña
	
	# 1. Si ya estamos en o sobre la cota de la montaña, expulsar suavemente cuesta abajo (idéntico a Player)
	if cur_h >= threshold:
		if grad.length_squared() > 0.0001:
			var downhill = -grad.normalized()
			global_position += downhill * 3.0
		else:
			for angle_deg in [0, 45, 90, 135, 180, 225, 270, 315]:
				var dir_rad = deg_to_rad(angle_deg)
				var test_p = global_position + Vector2(cos(dir_rad), sin(dir_rad)) * 32.0
				if map_node.get_terrain_height_at_pos(test_p) < threshold:
					global_position += Vector2(cos(dir_rad), sin(dir_rad)) * 4.0
					break
		target_position = global_position
		return
		
	# 2. Vector de avance deseado hacia target_position
	var move_disp = target_position - global_position
	var dist = move_disp.length()
	if dist <= 0.5:
		return
		
	var move_dir = move_disp / dist
	var perp_dir = Vector2(-move_dir.y, move_dir.x)
	
	# Envergadura según tipo de entidad (bosses tienen envergadura mayor)
	var wingspan = 24.0 if entity_type >= 101 else 16.0
	var probe_dist = max(34.0, min(dist, 75.0))
	
	# Sondeo de 4 puntos frontales (centro, izquierda, derecha, y punto medio de avance)
	var p_center = global_position + move_dir * probe_dist
	var p_left = global_position + (move_dir * probe_dist) + (perp_dir * wingspan)
	var p_right = global_position + (move_dir * probe_dist) - (perp_dir * wingspan)
	var p_mid = global_position + move_dir * (probe_dist * 0.5)
	
	var h_fc = map_node.get_terrain_height_at_pos(p_center)
	var h_fl = map_node.get_terrain_height_at_pos(p_left)
	var h_fr = map_node.get_terrain_height_at_pos(p_right)
	var h_mid = map_node.get_terrain_height_at_pos(p_mid)
	var max_forward_h = max(h_mid, max(h_fc, max(h_fl, h_fr)))
	
	# Verificar si target_position cae dentro de la elevación
	var h_tgt = map_node.get_terrain_height_at_pos(target_position)
	if h_tgt >= threshold:
		max_forward_h = max(max_forward_h, h_tgt)
		
	if max_forward_h >= threshold:
		# La montaña bloquea el avance frontal: intentar deslizamiento tangencial (slide) a lo largo de la ladera
		if grad.length_squared() > 0.0001:
			var wall_normal = -grad.normalized() # Normal apuntando hacia el terreno plano
			var slide_vec = move_disp.slide(wall_normal)
			if slide_vec.length_squared() > 1.0:
				var slide_target = global_position + slide_vec.normalized() * probe_dist
				if map_node.get_terrain_height_at_pos(slide_target) < threshold:
					target_position = global_position + slide_vec.normalized() * min(dist, 60.0)
					return
		# Deslizamiento ortogonal independiente (X e Y)
		if abs(move_disp.x) > 0.1:
			var test_x = global_position + Vector2(sign(move_disp.x), 0) * probe_dist
			if map_node.get_terrain_height_at_pos(test_x) < threshold:
				target_position.y = global_position.y
				return
		if abs(move_disp.y) > 0.1:
			var test_y = global_position + Vector2(0, sign(move_disp.y)) * probe_dist
			if map_node.get_terrain_height_at_pos(test_y) < threshold:
				target_position.x = global_position.x
				return
		# Bloqueo total: frenar avance en seco contra la pared montañosa
		target_position = global_position

# ==============================================================================
# DIMENSIÓN EXTRAÑA - Métodos de Activación y VFX
# ==============================================================================

func activate_strange_dimension(duration: float = 5.0) -> void:
	# Activar el estado de dimensión extraña en el entity
	set_meta("strange_dimension_active", true)
	set_meta("strange_dimension_start", Time.get_ticks_msec() / 1000.0)
	set_meta("strange_dimension_duration", duration)
	
	# Emitir señal para que el sistema maneje el estado
	if has_signal("strange_dimension_activated"):
		emit_signal("strange_dimension_activated", duration)
	
	print("[STRANGE_DIMENSION] Dimensión activada por ", duration, "s")

func _spawn_strange_dimension_vfx() -> void:
	# Spawnear el VFX del portal en la posición actual del entity
	if not is_instance_valid(_3d_model) and not is_instance_valid(world_root_3d):
		return
	
	var map_node = _get_map_node()
	if not is_instance_valid(map_node):
		return
	
	var s_factor = map_node.scale_factor if "scale_factor" in map_node else 0.02
	var correction_z = map_node.correction_z if "correction_z" in map_node else 1.41421356
	
	var pos_3d = Vector3(global_position.x * s_factor, 0.5, global_position.y * s_factor * correction_z)
	
	# Crear portal 3D en el SubViewport
	if is_instance_valid(map_node.get("sub_viewport")):
		var vp = map_node.sub_viewport
		var portal_3d = Node3D.new()
		portal_3d.name = "StrangeDimensionPortal"
		portal_3d.position = pos_3d
		vp.add_child(portal_3d)
		
		# Núcleo del portal (esfera violeta)
		_ensure_entity_vfx_static_cache()
		var core = MeshInstance3D.new()
		core.name = "PortalCore"
		core.mesh = _sd_core_mesh
		core.material_override = _sd_core_mat
		portal_3d.add_child(core)
		
		# Anillo exterior del portal
		var ring = MeshInstance3D.new()
		ring.name = "PortalRing"
		ring.mesh = _sd_ring_mesh
		ring.material_override = _sd_ring_mat
		portal_3d.add_child(ring)
		
		# Luz violeta
		var light = OmniLight3D.new()
		light.light_color = Color(0.6, 0.1, 0.9)
		light.light_energy = 8.0
		light.omni_range = 10.0
		portal_3d.add_child(light)
		
		# Auto-destruir el portal después de la duración
		var duration = get_meta("strange_dimension_duration", 5.0)
		var tw_portal := portal_3d.create_tween()
		tw_portal.tween_interval(duration + 1.0)
		tw_portal.tween_callback(portal_3d.queue_free)

# ==============================================================================

func _ensure_outside_terrain_wall() -> void:
	var map_node = _get_map_node()
	if not is_instance_valid(map_node) or not map_node.has_method("get_terrain_height_at_pos"):
		return
	var threshold = 0.8
	if "terrain_collision_height_threshold" in map_node and map_node.terrain_collision_height_threshold > 0.0:
		threshold = float(map_node.terrain_collision_height_threshold)
	elif "max_ship_terrain_height" in map_node and map_node.max_ship_terrain_height > 0.0:
		threshold = float(map_node.max_ship_terrain_height)
	elif "terrain_height_threshold" in map_node and map_node.terrain_height_threshold > 0.0:
		threshold = float(map_node.terrain_height_threshold)
	var cur_h = map_node.get_terrain_height_at_pos(global_position)
	if cur_h >= threshold:
		var step = 16.0
		var h_px = map_node.get_terrain_height_at_pos(global_position + Vector2(step, 0))
		var h_nx = map_node.get_terrain_height_at_pos(global_position + Vector2(-step, 0))
		var h_py = map_node.get_terrain_height_at_pos(global_position + Vector2(0, step))
		var h_ny = map_node.get_terrain_height_at_pos(global_position + Vector2(0, -step))
		var grad = Vector2(h_px - h_nx, h_py - h_ny)
		if grad.length_squared() > 0.0001:
			global_position += (-grad.normalized()) * 3.0

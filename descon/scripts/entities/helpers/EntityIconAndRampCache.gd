class_name EntityIconAndRampCache
extends RefCounted

# ============================================================
# Caché estática de íconos de combate, rampas de propulsión,
# materiales de naufragio y liberación segura de nodos 3D.
# Extraído de Entity.gd.
# ============================================================

static var _combat_icon_cache: Dictionary = {}
static var _prop_tier_ramps: Array = []
static var _wreckage_ring_mat: StandardMaterial3D = null
static var _wreckage_bar_mat: StandardMaterial3D = null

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


static func norm_action_key(raw: String) -> String:
	var s = raw.strip_edges().to_lower()
	s = s.replace("á", "a").replace("é", "e").replace("í", "i").replace("ó", "o").replace("ú", "u")
	s = s.replace("-", " ").replace("_", " ")
	return s


static func get_action_icon_texture(action_key: String, prefer_ammo: bool = false) -> Texture2D:
	var norm = norm_action_key(action_key)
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
					if norm_action_key(str(sk_k)) == norm and typeof(skills_cfg[sk_k]) == TYPE_DICTIONARY:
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


static func make_prop_ramp(offsets: PackedFloat32Array, colors: PackedColorArray) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


static func get_prop_tier_ramp(tier: int) -> GradientTexture1D:
	if _prop_tier_ramps.is_empty():
		_prop_tier_ramps.append(make_prop_ramp(
			PackedFloat32Array([0, 0.15, 0.5, 1]),
			PackedColorArray([
				Color(0.4, 2.8, 3.6, 1.0),
				Color(0.1, 1.6, 2.4, 0.9),
				Color(0.02, 0.5, 1.0, 0.5),
				Color(0, 0, 0, 0),
			])
		))
		_prop_tier_ramps.append(make_prop_ramp(
			PackedFloat32Array([0, 0.15, 0.5, 1]),
			PackedColorArray([
				Color(0.15, 0.55, 5.8, 1.0),
				Color(0.05, 0.2, 4.6, 0.95),
				Color(0.01, 0.05, 2.2, 0.55),
				Color(0, 0, 0, 0),
			])
		))
		_prop_tier_ramps.append(make_prop_ramp(
			PackedFloat32Array([0, 0.15, 0.5, 1]),
			PackedColorArray([
				Color(5.2, 3.4, 0.35, 1.0),
				Color(4.2, 1.9, 0.1, 0.95),
				Color(2.0, 0.6, 0.03, 0.55),
				Color(0, 0, 0, 0),
			])
		))
		_prop_tier_ramps.append(make_prop_ramp(
			PackedFloat32Array([0, 0.15, 0.5, 1]),
			PackedColorArray([
				Color(5.6, 0.45, 0.3, 1.0),
				Color(4.6, 0.12, 0.1, 0.95),
				Color(2.2, 0.03, 0.03, 0.5),
				Color(0, 0, 0, 0),
			])
		))
		_prop_tier_ramps.append(make_prop_ramp(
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


static func disable_shadows_and_materials_recursive(node: Node) -> void:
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
		disable_shadows_and_materials_recursive(child)


static func safe_free_3d_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is Node3D:
		node.visible = false
		disable_shadows_and_materials_recursive(node)
	var p = node.get_parent()
	if is_instance_valid(p):
		p.remove_child(node)
	node.queue_free()


static func get_wreckage_ring_mat() -> StandardMaterial3D:
	if _wreckage_ring_mat == null:
		_wreckage_ring_mat = StandardMaterial3D.new()
		_wreckage_ring_mat.albedo_color = Color(0.35, 0.32, 0.3)
		_wreckage_ring_mat.metallic = 0.6
		_wreckage_ring_mat.roughness = 0.7
		_wreckage_ring_mat.emission_enabled = true
		_wreckage_ring_mat.emission = Color(0.02, 0.01, 0.03)
	return _wreckage_ring_mat


static func get_wreckage_bar_mat() -> StandardMaterial3D:
	if _wreckage_bar_mat == null:
		_wreckage_bar_mat = StandardMaterial3D.new()
		_wreckage_bar_mat.albedo_color = Color(0.4, 0.38, 0.35)
		_wreckage_bar_mat.metallic = 0.5
		_wreckage_bar_mat.roughness = 0.8
		_wreckage_bar_mat.emission_enabled = true
		_wreckage_bar_mat.emission = Color(0.02, 0.01, 0.02)
	return _wreckage_bar_mat

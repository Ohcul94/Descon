extends Node2D
class_name SkillController

# SkillController.gd (v1.3 - Fixed Stuck Indicator)
# Maneja el apuntado, indicadores y modos de disparo (Quick Cast / On Release / Cancelar)

enum CastMode { QUICK_CAST, ON_RELEASE, NORMAL_CAST }
enum SkillType { DIRECTIONAL, POINT_CLICK, AREA, INSTANT }

static func _safe_float(val, default_val: float = 0.0) -> float:
	if val is float: return val
	if val is int: return float(val)
	if val is String: return val.to_float()
	if val is Dictionary:
		if val.has("max"): return _safe_float(val["max"], default_val)
		elif val.has("value"): return _safe_float(val["value"], default_val)
		elif val.has("base"): return _safe_float(val["base"], default_val)
		elif val.has("radius"): return _safe_float(val["radius"], default_val)
		elif val.has("range"): return _safe_float(val["range"], default_val)
	return default_val

var current_skill: Dictionary = {}
var is_aiming: bool = false
var selected_target: Node2D = null

# Configuración del usuario
var config = {
	"cast_mode": CastMode.ON_RELEASE,
	"show_range": true,
	"indicator_color": Color(0, 1, 1, 0.4)
}

func _ready():
	set_process(true)
	z_index = 5
	top_level = false
	
	# v260.98: Cargar configuración persistente
	if get_node_or_null("/root/SettingsManager"):
		config.cast_mode = SettingsManager.get_cast_mode()

var external_aim_vector: Vector2 = Vector2.ZERO # v266.680: Para apuntado MOBA desde HUD
var buffered_skill_data: Dictionary = {} # v266.920: Input Buffering
var buffer_timer: float = 0.0
const BUFFER_WINDOW: float = 0.5 # Segundos que vive un input en la cola

# Charge mechanic for PROVOCACION (Galio W style)
var _charge_start_time: float = 0.0
var _is_charging: bool = false
const MAX_CHARGE_TIME: float = 3.0

func _process(delta):
	if is_aiming:
		queue_redraw()
		_update_targeting()
	
	if _is_charging:
		var elapsed = (Time.get_ticks_msec() / 1000.0) - _charge_start_time
		if elapsed >= MAX_CHARGE_TIME:
			var parent = get_parent()
			if parent and parent.has_method("_on_skill_executed"):
				_is_charging = false
				is_aiming = false
				queue_redraw()
				parent._on_skill_executed({
					"skill_id": current_skill.get("id", ""),
					"angle": 0.0,
					"target": null,
					"pos": parent.global_position
				})
			return
		queue_redraw()
	
	# v266.920: Procesar buffer de entrada
	if buffer_timer > 0:
		buffer_timer -= delta
		if not is_aiming and not buffered_skill_data.is_empty():
			var data = buffered_skill_data.duplicate()
			buffered_skill_data = {}
			buffer_timer = 0.0
			start_aiming(data)
	elif not buffered_skill_data.is_empty():
		buffered_skill_data = {}

func _unhandled_input(event):
	if is_aiming:
		var is_press = false
		var is_cancel = false
		var screen_pos = Vector2.ZERO
		
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT:
				var mode = config.cast_mode
				# v266.133: En ON_RELEASE, el mouse NO dispara la habilidad
				if mode == CastMode.ON_RELEASE:
					return 
				if event.pressed:
					is_press = true
					screen_pos = event.position
			elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				is_cancel = true
		elif event is InputEventScreenTouch and event.pressed:
			is_press = true
			screen_pos = event.position
			
		if is_cancel:
			cancel_aiming()
			get_viewport().set_input_as_handled()
			return
			
		if is_press:
			var world_pos = _screen_to_world_pos(screen_pos)
			var s_type = current_skill.get("type", -1)
			if s_type == SkillType.POINT_CLICK:
				var t = _find_target_at_pos(world_pos)
				if is_instance_valid(t):
					selected_target = t
			elif s_type == SkillType.AREA or s_type == SkillType.DIRECTIONAL:
				external_aim_vector = world_pos - global_position
				var max_r = _safe_float(current_skill.get("range", 500.0), 500.0)
				if max_r > 0 and external_aim_vector.length() > max_r:
					external_aim_vector = external_aim_vector.normalized() * max_r
			
			execute_skill()
			get_viewport().set_input_as_handled()

func _screen_to_world_pos(screen_pos: Vector2) -> Vector2:
	var parent_entity = get_parent()
	var map_node = parent_entity._get_map_node() if parent_entity and parent_entity.has_method("_get_map_node") else null
	if is_instance_valid(map_node):
		var cam3d: Camera3D = map_node.get("camera_3d")
		var sub_vp: SubViewport = map_node.get("sub_viewport")
		if is_instance_valid(cam3d) and is_instance_valid(sub_vp) and not map_node.use_orthogonal:
			var container = map_node.get("viewport_container")
			var container_offset = container.global_position if is_instance_valid(container) else Vector2.ZERO
			var sub_size = Vector2(sub_vp.size) if sub_vp.size.x > 0 else Vector2.ZERO
			var container_size = Vector2(container.size) if is_instance_valid(container) and container.size.x > 0 else Vector2.ZERO
			var local_screen = screen_pos - container_offset
			# v1001.0: unidades de contenido -> unidades locales del contenedor
			if is_instance_valid(container):
				var cont_scale = Vector2(container.scale)
				if cont_scale.x != 0.0 and cont_scale.y != 0.0:
					local_screen /= cont_scale
			if container_size.x > 0 and sub_size.x > 0:
				local_screen *= sub_size / container_size
			var ray_from = cam3d.project_ray_origin(local_screen)
			var ray_dir = cam3d.project_ray_normal(local_screen)
			var hit = Plane(Vector3.UP, 0.0).intersects_ray(ray_from, ray_dir * 3000.0)
			if hit != null:
				var sf = map_node.scale_factor if "scale_factor" in map_node else 0.02
				var cz = map_node.correction_z if "correction_z" in map_node else 1.41421356
				return Vector2(hit.x / sf, hit.z / (sf * cz))
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos

func _get_active_hud_target() -> Node2D:
	var main_hud = get_tree().root.find_child("MainHUD", true, false)
	if is_instance_valid(main_hud) and is_instance_valid(main_hud.get("_target_entity")):
		var t = main_hud._target_entity
		if is_instance_valid(t) and not t.is_dead and t.visible:
			if t.get("in_strange_dimension") == true or t.get("is_in_strange_dimension") == true:
				return null
			return t
	return null

func _is_target_valid_for_skill(target: Node2D) -> bool:
	if not is_instance_valid(target) or target.get("is_dead") == true or target.get("is_resource_node") == true: return false
	if target.get("in_strange_dimension") == true or target.get("is_in_strange_dimension") == true: return false
	var s_name = current_skill.get("skill_name", "")
	var filters = current_skill.get("filters", {})
	var parent_entity = get_parent()
	
	if s_name == "VÍNCULO VITAL" and target == parent_entity:
		return false
		
	var needs_allies = bool(filters.get("allies", false))
	var needs_enemies = bool(filters.get("enemies", false))
	
	var is_totem = target.get("is_healer_totem") == true
	
	if needs_allies and not needs_enemies:
		if is_totem:
			return true
		if target.is_in_group("enemies"):
			return false
		if target == parent_entity and s_name == "VÍNCULO VITAL":
			return false
		return true
	elif needs_enemies and not needs_allies:
		if is_totem:
			return false
		return target.is_in_group("enemies")
		
	return true

func _find_closest_ally_in_range(max_range: float) -> Node2D:
	var parent_entity = get_parent()
	var entities = get_tree().get_nodes_in_group("entities")
	var best_target = null
	var best_dist = max_range if max_range > 0 else 400.0
	
	for e in entities:
		if is_instance_valid(e) and e != parent_entity and not e.is_in_group("enemies"):
			if "is_dead" in e and e.is_dead: continue
			var d = parent_entity.global_position.distance_to(e.global_position)
			if d <= best_dist:
				best_dist = d
				best_target = e
	return best_target

func _update_targeting():
	# v302.2: Reset de hover global antes de buscar el nuevo
	get_tree().call_group("entities", "set", "is_hovered", false)
	
	# v302.4: Siempre buscar bajo el mouse/touch para el Highlight visual
	var is_mobile = get_node_or_null("/root/SettingsManager") and SettingsManager.mobile_mode
	var check_pos = get_global_mouse_position()
	
	if is_mobile and external_aim_vector != Vector2.ZERO:
		check_pos = global_position + external_aim_vector
	
	var target = _find_target_at_pos(check_pos)
	if is_instance_valid(target):
		target.is_hovered = true
		if target.has_node("HUD_Layer_Final"): target.get_node("HUD_Layer_Final").queue_redraw()
	
	if current_skill.get("type") == SkillType.POINT_CLICK:
		selected_target = target

func _find_target_at_pos(pos: Vector2) -> Node2D:
	# v302.7: Detección genérica por posición con filtros de habilidad (Funciona en PC y Móvil)
	var entities = get_tree().get_nodes_in_group("entities")
	var best_target = null
	var is_mobile = get_node_or_null("/root/SettingsManager") and SettingsManager.mobile_mode
	var min_dist = 130.0 if is_mobile else 60.0 # Tolerancia ampliada para pantalla táctil
	
	for e in entities:
		if is_instance_valid(e) and not e.is_dead:
			if not _is_target_valid_for_skill(e):
				continue
			var visual_pos = e.get_visual_position() if e.has_method("get_visual_position") else e.global_position
			var dist = visual_pos.distance_to(pos)
			
			if dist < min_dist:
				min_dist = dist
				best_target = e
			
	return best_target

func _find_target_under_mouse() -> Node2D:
	# Fallback para compatibilidad, ahora usa la función genérica
	return _find_target_at_pos(get_global_mouse_position())

func start_aiming(skill_data: Dictionary):
	# v266.920: Si ya estamos apuntando OTRA cosa, guardamos esta en el buffer
	if is_aiming and current_skill.get("id") != skill_data.id:
		buffered_skill_data = skill_data
		buffer_timer = BUFFER_WINDOW
		return

	current_skill = skill_data
	is_aiming = true
	queue_redraw()
	
	# PROVOCACION: Iniciar carga tipo Galio W
	var s_name = skill_data.get("skill_name", "")
	if s_name == "PROVOCACION":
		_charge_start_time = Time.get_ticks_msec() / 1000.0
		_is_charging = true
	
	var is_mobile = false
	if get_node_or_null("/root/SettingsManager"):
		is_mobile = SettingsManager.mobile_mode
	
	# En MODO CELULAR: Nunca dispara al presionar.
	# El HUD siempre llama execute_skill() al soltar el dedo (on_release).
	# Así el jugador puede arrastrar para apuntar antes de soltar.
	if is_mobile:
		return
	
	# MODO PC: Comportamiento clásico según cast_mode configurado
	if current_skill.get("type") == SkillType.INSTANT:
		if s_name != "PROVOCACION" and config.cast_mode != CastMode.ON_RELEASE:
			execute_skill()
		return
	
	if config.cast_mode == CastMode.QUICK_CAST:
		execute_skill()

# Regla única para habilidades de ÁREA cuando en móvil se toca el botón sin arrastrar.
# Devuelve el desplazamiento en espacio LOCAL de la nave (RIGHT = frente).
# Tanto execute_skill() como _draw() usan esta función para que el indicador
# SIEMPRE coincida con la posición real donde se lanza la habilidad.
func _mobile_tap_area_offset(skill_name: String, max_range: float) -> Vector2:
	var dist = max_range if max_range > 0.0 else 300.0
	# Baliza y Resurrección: al alcance máximo en la dirección de la nave.
	# El resto (Regeneración Alfa, etc.): bajo la nave.
	if skill_name == "BALIZA DE CURACION" or skill_name == "RESURRECCIÓN" or skill_name == "RESURRECCION":
		return Vector2.RIGHT * dist
	return Vector2.ZERO

func execute_skill():
	# Bloquear ejecución solo en modo paneo (cámara libre sin seguir al jugador)
	if get_node_or_null("/root/SettingsManager") and SettingsManager.cam_free_active and not SettingsManager.cam_free_orbit:
		is_aiming = false
		queue_redraw()
		return
	
	# v266.840: Separación Drástica PC vs CELU
	if not is_aiming: return
	
	var is_mobile = false
	if get_node_or_null("/root/SettingsManager"):
		is_mobile = SettingsManager.mobile_mode
	
	var payload = {
		"skill_id": current_skill.id,
		"angle": 0.0,
		"target": null,
		"pos": Vector2.ZERO,
		"is_mobile_tap": is_mobile and (external_aim_vector == Vector2.ZERO)
	}
	
	var s_name = current_skill.get("skill_name", "")
	var s_type = current_skill.get("type", -1)
	var filters = current_skill.get("filters", {})
	var max_range = _safe_float(current_skill.get("range", 500.0), 500.0)
	var active_hud_target = _get_active_hud_target()
	
	if is_mobile:
		# --- MODO CELULAR: Arrastre o Tap ---
		if external_aim_vector != Vector2.ZERO and (s_type == SkillType.DIRECTIONAL or s_type == SkillType.AREA):
			payload.angle = external_aim_vector.angle()
			payload.pos = global_position + external_aim_vector
			payload.target = selected_target
		else:
			# Tap simple en botón o habilidad PointClick/Instant
			var fwd = Vector2.RIGHT.rotated(get_parent().rotation)
			payload.angle = get_parent().rotation
			payload.pos = global_position + fwd * min(max_range, 100.0)
			
			if s_type == SkillType.AREA:
				# Áreas: misma regla que el indicador (_mobile_tap_area_offset).
				# Baliza/Resurrección van al alcance máximo al frente; el resto
				# (Regeneración Alfa) cae bajo la nave, donde se dibuja el orbe.
				payload.target = null
				var tap_offset = _mobile_tap_area_offset(s_name, max_range)
				payload.pos = global_position + tap_offset.rotated(get_parent().rotation)
			elif s_type == SkillType.POINT_CLICK:
				# Habilidades Point & Click (Reflect, Escudo Celular, Vínculo Vital):
				if is_instance_valid(selected_target) and _is_target_valid_for_skill(selected_target):
					payload.target = selected_target
				elif is_instance_valid(active_hud_target) and _is_target_valid_for_skill(active_hud_target):
					payload.target = active_hud_target
				elif s_name == "VÍNCULO VITAL":
					payload.target = _find_closest_ally_in_range(max_range)
				else:
					# Como Escudo Celular y Reflect: si no hay target aliado seleccionado, auto-lanzar a self
					payload.target = get_parent()
			elif filters.get("allies", false) and not filters.get("enemies", false):
				# Habilidades puras de soporte/auto-cura (Auto-reparación, Escudo celular)
				payload.target = get_parent()
	else:
		# --- MODO PC: Mouse Clásico ---
		var entity_exec = get_parent()
		var map_node_exec = entity_exec._get_map_node() if entity_exec.has_method("_get_map_node") else null
		var cam3d_exec = map_node_exec.get("camera_3d") if is_instance_valid(map_node_exec) else null
		var sub_vp_exec = map_node_exec.get("sub_viewport") if is_instance_valid(map_node_exec) else null
		var is_persp = is_instance_valid(cam3d_exec) and is_instance_valid(sub_vp_exec) and (not map_node_exec.use_orthogonal)
		
		var target_pos: Vector2
		if is_persp:
			# v420.5: Usar la posición del cursor 3D world-space del mapa
			var wp = map_node_exec.get("mouse_world_pos_2d") if is_instance_valid(map_node_exec) else null
			if wp != null and wp != Vector2.ZERO:
				target_pos = wp
			else:
				target_pos = get_global_mouse_position()
		else:
			target_pos = get_global_mouse_position()
		
		if current_skill.get("skill_name", "") == "PROVOCACION":
			payload.angle = 0.0
			payload.pos = global_position
			payload.target = null
		else:
			payload.angle = (target_pos - global_position).angle()
			payload.pos = target_pos
			payload.target = selected_target
			
			# Fallback en PC si no tenía el cursor encima pero tiene el target seleccionado en el TargetFrame
			if s_type == SkillType.POINT_CLICK and payload.target == null:
				if is_instance_valid(active_hud_target) and _is_target_valid_for_skill(active_hud_target):
					payload.target = active_hud_target
	
	# Limpiar estado (excepto external_aim_vector, que se necesita en activate())
	is_aiming = false
	_is_charging = false
	selected_target = null
	queue_redraw()
	
	if get_parent().has_method("_on_skill_executed"):
		get_parent()._on_skill_executed(payload)
	
	# Limpiar el vector DESPUÉS de ejecutar la skill (Blink lo necesita en activate())
	external_aim_vector = Vector2.ZERO

func cancel_aiming():
	is_aiming = false
	_is_charging = false
	selected_target = null
	queue_redraw()
	print("[SKILL] Apuntado cancelado.")

func _draw():
	if not is_aiming: return
	
	# v325.2: Detectar perspectiva 3D y crear proyector local
	var parent_entity = get_parent()
	var parent_map = parent_entity._get_map_node() if parent_entity.has_method("_get_map_node") else null
	var use_perspective = is_instance_valid(parent_map) and not parent_map.use_orthogonal
	var cam3d: Camera3D = null
	var sub_vp: SubViewport = null
	if use_perspective:
		cam3d = parent_map.get("camera_3d")
		sub_vp = parent_map.get("sub_viewport")
		use_perspective = is_instance_valid(cam3d) and is_instance_valid(sub_vp)
	
	var s_factor = parent_map.scale_factor if is_instance_valid(parent_map) else 0.02
	var correction_z = parent_map.correction_z if is_instance_valid(parent_map) else 1.41421356
	
	var aim_y = 1.0
	if is_instance_valid(parent_entity):
		if is_instance_valid(parent_entity.get("world_root_3d")):
			aim_y = parent_entity.world_root_3d.position.y
		elif parent_entity.has_method("_aim_height"):
			aim_y = parent_entity._aim_height()

	var _proj = func(offset_2d: Vector2, custom_y: float = -999.0) -> Vector2:
		if not use_perspective:
			return offset_2d
		var h_3d = custom_y if custom_y > -900.0 else aim_y
		var world_offset = offset_2d.rotated(parent_entity.rotation)
		var world_2d = parent_entity.global_position + world_offset
		var pos_3d = Vector3(world_2d.x * s_factor, h_3d, world_2d.y * s_factor * correction_z)
		if cam3d.is_position_behind(pos_3d):
			return offset_2d
		var sv_px = cam3d.unproject_position(pos_3d)
		var container = parent_map.viewport_container if parent_map else null
		var sub_size = Vector2(sub_vp.size) if is_instance_valid(sub_vp) and sub_vp.size.x > 0 else Vector2.ZERO
		var container_size = Vector2(container.size) if is_instance_valid(container) and container.size.x > 0 else Vector2.ZERO
		if sub_size.x > 0 and container_size.x > 0 and sub_size != container_size:
			sv_px *= container_size / sub_size
		var container_offset = Vector2.ZERO
		if is_instance_valid(container):
			container_offset = container.global_position
			# v1001.0: unidades locales del contenedor -> unidades de contenido
			sv_px = container_offset + sv_px * Vector2(container.scale)
		else:
			sv_px += container_offset
		var world_2d_vis = get_viewport().get_canvas_transform().affine_inverse() * sv_px
		return to_local(world_2d_vis)

	var s_name = current_skill.get("skill_name", "")

	if current_skill.get("type") == SkillType.INSTANT:
		if s_name == "PROVOCACION":
			# Indicador de carga proyectado en 3D a escala real 1:1
			var radius_val = 220.0
			if GameConstants.SKILLS_DATA.has(s_name):
				radius_val = _safe_float(GameConstants.SKILLS_DATA[s_name].get("radius", 220.0), 220.0)
			
			var elapsed = min((Time.get_ticks_msec() / 1000.0) - _charge_start_time, MAX_CHARGE_TIME)
			var charge_pct = elapsed / MAX_CHARGE_TIME
			
			var draw_color = Color(1.0, 0.25, 0.2, 0.45)
			var fill_color = Color(1.0, 0.6, 0.1, 0.7)
			
			# Círculo de rango máximo real
			if use_perspective:
				var steps = 64
				var pts_max = PackedVector2Array()
				for i in range(steps + 1):
					var ang = (float(i) / steps) * TAU
					pts_max.append(_proj.call(Vector2(cos(ang), sin(ang)) * radius_val))
				draw_polyline(pts_max, draw_color, 1.5)
			else:
				draw_arc(Vector2.ZERO, radius_val, 0, TAU, 64, draw_color, 1.5)
				
			# Círculo de expansión de carga
			var current_r = radius_val * charge_pct
			if use_perspective:
				var steps = 64
				var pts_charge = PackedVector2Array()
				for i in range(steps + 1):
					var ang = (float(i) / steps) * TAU
					pts_charge.append(_proj.call(Vector2(cos(ang), sin(ang)) * current_r))
				draw_polyline(pts_charge, fill_color, 2.5)
				
				if charge_pct >= 0.95:
					var pts_flash = PackedVector2Array()
					for i in range(steps + 1):
						var ang = (float(i) / steps) * TAU
						pts_flash.append(_proj.call(Vector2(cos(ang), sin(ang)) * radius_val * 1.05))
					draw_polyline(pts_flash, Color(1.0, 1.0, 1.0, 0.4 + sin(Time.get_ticks_msec() / 80.0) * 0.3), 3.0)
			else:
				draw_arc(Vector2.ZERO, current_r, 0, TAU, 64, fill_color, 2.5)
				if charge_pct >= 0.95:
					draw_arc(Vector2.ZERO, radius_val * 1.05, 0, TAU, 64, Color(1.0, 1.0, 1.0, 0.4 + sin(Time.get_ticks_msec() / 80.0) * 0.3), 3.0)
		elif current_skill.get("id", "") == "ultimate" and config.get("show_range", true):
			var u_range = _safe_float(current_skill.get("range", 0.0), 0.0)
			if u_range > 0.0:
				var u_col = config.get("indicator_color", Color(0, 1, 1, 0.4))
				if use_perspective:
					var steps = 64
					var pts_u = PackedVector2Array()
					for i in range(steps + 1):
						var ang = (float(i) / steps) * TAU
						pts_u.append(_proj.call(Vector2(cos(ang), sin(ang)) * u_range))
					draw_polyline(pts_u, u_col, 2.0)
				else:
					draw_arc(Vector2.ZERO, u_range, 0, TAU, 64, u_col, 2.0)
		return
	
	var range_val: float = 0.0
	if current_skill != null and current_skill.has("range"):
		range_val = _safe_float(current_skill.get("range"), 0.0)
	if range_val <= 0.0 and GameConstants and "SKILLS_DATA" in GameConstants and GameConstants.SKILLS_DATA.has(s_name):
		var r_data = GameConstants.SKILLS_DATA[s_name].get("range")
		if r_data != null:
			range_val = _safe_float(r_data, 0.0)
	if range_val <= 0.0:
		range_val = 500.0
	var color = config.indicator_color
	
	# Obtener la posición visual del origen (la nave del jugador)
	var origin_vis: Vector2 = global_position
	if use_perspective and parent_entity.has_method("get_visual_position"):
		var vp = parent_entity.get_visual_position()
		if vp != Vector2.ZERO:
			origin_vis = vp
	
	# Dibujar círculo de rango máximo (proyectando puntos individuales a la altura de vuelo o al suelo)
	if range_val > 0.0:
		if use_perspective:
			# Construir el arco punto a punto proyectado a la altura de la nave (aim_y) o al suelo para habilidades de suelo/bombas
			var is_ground_skill = (current_skill != null and (current_skill.get("type") == SkillType.AREA))
			var circle_y = 0.0 if is_ground_skill else aim_y
			var steps = 64
			var pts = PackedVector2Array()
			for i in range(steps + 1):
				var ang = (float(i) / steps) * TAU
				var local_pt = Vector2(cos(ang), sin(ang)) * range_val
				pts.append(_proj.call(local_pt, circle_y))
			draw_polyline(pts, color, 2.0)
		else:
			draw_arc(Vector2.ZERO, range_val, 0, TAU, 64, color, 2.0)
	
	# v420.5: El aim_vec lee mouse_world_pos_2d del mapa (calculado por el cursor 3D world-space).
	var is_mobile = get_node_or_null("/root/SettingsManager") and SettingsManager.mobile_mode
	var aim_vec: Vector2
	if external_aim_vector != Vector2.ZERO:
		aim_vec = external_aim_vector.rotated(-get_parent().rotation)
	else:
		if is_mobile:
			aim_vec = Vector2.ZERO
			# Preview coherente con el tap sin arrastre: un ÁREA debe dibujarse
			# exactamente donde se lanzará (misma regla que execute_skill).
			if current_skill.get("type") == SkillType.AREA:
				aim_vec = _mobile_tap_area_offset(s_name, range_val)
		else:
			if use_perspective:
				if is_instance_valid(parent_map) and parent_map.mouse_world_pos_2d != Vector2.ZERO:
					var diff_logic = parent_map.mouse_world_pos_2d - parent_entity.global_position
					aim_vec = diff_logic.rotated(-parent_entity.rotation)
				else:
					aim_vec = Vector2.ZERO
			else:
				aim_vec = get_local_mouse_position()
	
	# 2. Dibujar Indicador
	if current_skill.get("type") == SkillType.DIRECTIONAL:
		var dist = aim_vec.length()
		var end_point = aim_vec
		if range_val > 0 and dist > range_val:
			end_point = aim_vec.normalized() * range_val
		
		# Punto final proyectado a espacio visual (perspectiva 3D a la altura de la nave)
		var end_proj = _proj.call(end_point, aim_y)
		var origin_local = to_local(origin_vis) if use_perspective else Vector2.ZERO
		
		# v2.9: Ocultar línea central genérica para teletransporte, minas, barrera, melee o tesla (este último dibuja su propia franja fija al rango)
		var is_basic_melee: bool = (current_skill.id == "basic_attack" and str(current_skill.get("basicCategory", "")) == "melee")
		var is_basic_tesla: bool = (current_skill.id == "basic_attack" and str(current_skill.get("basicCategory", "")) == "tesla")
		if s_name != "BLINK" and s_name != "REGENERACIÓN ALFA" and s_name != "DIMENSIÓN EXTRAÑA" and current_skill.id != "mine" and current_skill.id != "emp" and current_skill.id != "melee" and s_name != "BARRERA DE VIENTO" and not is_basic_melee and not is_basic_tesla:
			draw_line(origin_local, end_proj, Color(color.r, color.g, color.b, 0.6), 3.0)
		
		if current_skill.id == "emp":
			var dir = aim_vec.normalized()
			if aim_vec.length() < 0.1:
				dir = Vector2.RIGHT
			end_point = dir * range_val
			end_proj = _proj.call(end_point, aim_y)
			draw_line(origin_local, end_proj, Color(0.1, 0.5, 1.0, 0.25), 60.0)
			draw_line(origin_local, end_proj, Color(0.3, 0.7, 1.0, 0.65), 3.0)
		elif current_skill.id == "electron":
			var radius_val = _safe_float(current_skill.get("explosionRadius", 120.0), 120.0)
			var draw_color = Color(0.2, 0.7, 1.0, 0.5)
			var fill_color = Color(0.2, 0.7, 1.0, 0.1)
			if use_perspective:
				var steps = 48
				var pts_circle = PackedVector2Array()
				for i in range(steps + 1):
					var ang = (float(i) / steps) * TAU
					var pt = end_point + Vector2(cos(ang), sin(ang)) * radius_val
					pts_circle.append(_proj.call(pt, aim_y))
				draw_polyline(pts_circle, draw_color, 2.0)
				draw_circle(end_proj, 8.0, draw_color)
			else:
				draw_arc(end_point, radius_val, 0, TAU, 64, draw_color, 2.0)
				draw_circle(end_point, radius_val, fill_color)
				draw_circle(end_point, 8.0, draw_color)
		elif current_skill.id == "melee":
			var dir = aim_vec.normalized()
			if aim_vec.length() < 0.1:
				dir = Vector2.RIGHT
			end_point = dir * range_val
			
			var pts_izq = PackedVector2Array()
			var pts_der = PackedVector2Array()
			var pts_tras_izq = PackedVector2Array()
			var pts_tras_der = PackedVector2Array()
			
			var steps = 12
			for j in range(steps + 1):
				var t = float(j) / steps
				
				var theta_izq = -PI/2.0 + t * (PI/2.0)
				var pt_izq = Vector2(cos(theta_izq), sin(theta_izq)) * range_val
				pts_izq.append(_proj.call(pt_izq.rotated(dir.angle()), aim_y))
				
				var theta_der = PI/2.0 - t * (PI/2.0)
				var pt_der = Vector2(cos(theta_der), sin(theta_der)) * range_val
				pts_der.append(_proj.call(pt_der.rotated(dir.angle()), aim_y))
				
				var theta_tras_izq = -PI/2.0 - t * (PI/2.0)
				var pt_tras_izq = Vector2(cos(theta_tras_izq), sin(theta_tras_izq)) * range_val
				pts_tras_izq.append(_proj.call(pt_tras_izq.rotated(dir.angle()), aim_y))
				
				var theta_tras_der = PI/2.0 + t * (PI/2.0)
				var pt_tras_der = Vector2(cos(theta_tras_der), sin(theta_tras_der)) * range_val
				pts_tras_der.append(_proj.call(pt_tras_der.rotated(dir.angle()), aim_y))
				
			draw_polyline(pts_izq, Color(1.0, 0.45, 0.0, 0.55), 4.0)
			draw_polyline(pts_der, Color(1.0, 0.45, 0.0, 0.55), 4.0)
			draw_polyline(pts_tras_izq, Color(1.0, 0.45, 0.0, 0.35), 4.0)
			draw_polyline(pts_tras_der, Color(1.0, 0.45, 0.0, 0.35), 4.0)
			draw_circle(end_proj, 10.0, Color(1.0, 0.3, 0.0, 0.75))
			draw_circle(_proj.call(-end_point, aim_y), 10.0, Color(1.0, 0.3, 0.0, 0.45))
		elif s_name == "BARRERA DE VIENTO":
			var width_val = 150.0
			if GameConstants.SKILLS_DATA.has(s_name):
				width_val = _safe_float(GameConstants.SKILLS_DATA[s_name].get("width", 150.0), 150.0)
			var half_w = width_val / 2.0
			var perp_angle = end_point.angle() + (PI / 2.0)
			var wall_offset = Vector2(cos(perp_angle), sin(perp_angle)) * half_w
			
			var pt_a_proj = _proj.call(end_point - wall_offset, aim_y)
			var pt_b_proj = _proj.call(end_point + wall_offset, aim_y)
			draw_line(pt_a_proj, pt_b_proj, Color(0.3, 0.9, 1.0, 0.85), 4.0)
			
			var push_dir = end_point.normalized()
			var pt_a_raw = end_point - wall_offset
			var pt_b_raw = end_point + wall_offset
			draw_line(pt_a_proj, _proj.call(pt_a_raw + push_dir * 18.0, aim_y), Color(0.3, 0.9, 1.0, 0.4), 2.0)
			draw_line(pt_b_proj, _proj.call(pt_b_raw + push_dir * 18.0, aim_y), Color(0.3, 0.9, 1.0, 0.4), 2.0)
			draw_line(end_proj, _proj.call(end_point + push_dir * 25.0, aim_y), Color(0.3, 0.9, 1.0, 0.6), 2.0)
		elif is_basic_melee:
			var dir = aim_vec.normalized()
			if aim_vec.length() < 0.1:
				dir = Vector2.RIGHT
			var half_arc = deg_to_rad(clampf(float(current_skill.get("arcDeg", 120.0)), 20.0, 360.0)) * 0.5
			var arc_steps = 22
			var pts_arc = PackedVector2Array()
			pts_arc.append(origin_local)
			for k in range(arc_steps + 1):
				var ang = dir.angle() + lerpf(-half_arc, half_arc, float(k) / float(arc_steps))
				pts_arc.append(_proj.call(Vector2(cos(ang), sin(ang)) * range_val, aim_y))
			pts_arc.append(origin_local)
			draw_polyline(pts_arc, Color(color.r, color.g, color.b, 0.8), 2.5)
			# Marca discreta en el borde exterior para indicar hacia dónde apunta el arco sin línea central
			draw_circle(_proj.call(dir * range_val, aim_y), 5.0, Color(color.r, color.g, color.b, 0.85))
		elif is_basic_tesla:
			var t_dir: Vector2 = aim_vec.normalized() if aim_vec.length() >= 0.1 else Vector2.RIGHT
			var t_end_2d: Vector2 = t_dir * range_val
			var t_end_proj: Vector2 = _proj.call(t_end_2d, aim_y)
			var half_w: float = clampf(float(current_skill.get("lineWidth", 32.0)), 4.0, 300.0) * 0.5
			var perp: Vector2 = Vector2(-t_dir.y, t_dir.x) * half_w
			var p_a0: Vector2 = _proj.call(perp, aim_y)
			var p_b0: Vector2 = _proj.call(-perp, aim_y)
			var p_a1: Vector2 = _proj.call(t_end_2d + perp, aim_y)
			var p_b1: Vector2 = _proj.call(t_end_2d - perp, aim_y)
			var fill_rect := PackedVector2Array([p_a0, p_a1, p_b1, p_b0])
			draw_colored_polygon(fill_rect, Color(0.66, 0.35, 1.0, 0.14))
			draw_line(p_a0, p_a1, Color(0.66, 0.35, 1.0, 0.65), 1.5)
			draw_line(p_b0, p_b1, Color(0.66, 0.35, 1.0, 0.65), 1.5)
			draw_line(p_a1, p_b1, Color(0.66, 0.35, 1.0, 0.65), 1.5)
			draw_line(origin_local, t_end_proj, Color(0.78, 0.52, 1.0, 0.88), 2.5)
			draw_circle(t_end_proj, 5.0, Color(0.88, 0.68, 1.0, 0.95))
		else:
			draw_circle(end_proj, 8.0, color)
		
	elif current_skill.get("type") == SkillType.AREA:
		var dist = aim_vec.length()
		var end_point = aim_vec
		if range_val > 0 and dist > range_val:
			end_point = aim_vec.normalized() * range_val
		var end_proj = _proj.call(end_point, 0.0)
		var radius_val = 200.0
		if GameConstants.SKILLS_DATA.has(s_name):
			radius_val = _safe_float(GameConstants.SKILLS_DATA[s_name].get("radius", 200.0), 200.0)
		var draw_color = config.indicator_color
		var fill_color = Color(draw_color.r, draw_color.g, draw_color.b, 0.08)
		if s_name == "RESURRECCIÓN":
			draw_color = Color(0.9, 0.1, 0.9, 0.45)
			fill_color = Color(0.9, 0.1, 0.9, 0.1)
		elif s_name == "BALIZA DE CURACION":
			draw_color = Color(0.1, 0.9, 0.2, 0.35)
			fill_color = Color(0.1, 0.9, 0.2, 0.08)
		elif s_name == "PROVOCACION":
			draw_color = Color(1.0, 0.25, 0.2, 0.45)
		if s_name != "BLINK":
			if use_perspective:
				var steps = 64
				var pts_c = PackedVector2Array()
				for i in range(steps + 1):
					var ang = (float(i) / steps) * TAU
					pts_c.append(_proj.call(end_point + Vector2(cos(ang), sin(ang)) * radius_val, 0.0))
				draw_polyline(pts_c, draw_color, 2.0)
				draw_circle(end_proj, 8.0, draw_color)
			else:
				draw_arc(end_point, radius_val, 0, TAU, 64, draw_color, 2.0)
				draw_circle(end_point, radius_val, fill_color)
				draw_circle(end_point, 8.0, draw_color)
		else:
			draw_circle(end_proj, 8.0, draw_color)
		if s_name == "PROVOCACION":
			var time_scale = Time.get_ticks_msec() / 1000.0
			var charge_factor = fmod(time_scale * 1.5, 1.0)
			var charge_radius = radius_val * (1.0 - charge_factor)
			if use_perspective:
				var steps = 48
				var pts_charge = PackedVector2Array()
				for i in range(steps + 1):
					var ang = (float(i) / steps) * TAU
					pts_charge.append(_proj.call(end_point + Vector2(cos(ang), sin(ang)) * charge_radius, 0.0))
				draw_polyline(pts_charge, Color(1.0, 0.55, 0.1, 0.65), 1.5)
			else:
				draw_arc(end_point, charge_radius, 0, TAU, 48, Color(1.0, 0.55, 0.1, 0.65), 1.5)
	elif current_skill.get("type") == SkillType.POINT_CLICK:
		if selected_target:
			var t_pos: Vector2
			if use_perspective and selected_target.has_method("get_visual_position"):
				var vis = selected_target.get_visual_position()
				t_pos = to_local(vis) if vis != Vector2.ZERO else to_local(selected_target.global_position)
			else:
				t_pos = to_local(selected_target.global_position)
			draw_arc(t_pos, 40.0, 0, TAU, 32, Color.YELLOW, 3.0)
		else:
			if not is_mobile:
				if use_perspective:
					draw_circle(_proj.call(aim_vec), 15.0, Color(1, 1, 1, 0.2))
				else:
					draw_circle(aim_vec, 15.0, Color(1, 1, 1, 0.2))

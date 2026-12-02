extends Node2D
class_name HealerTotemTarget

# Nodo targeteable que representa al totem verdadero del Oráculo.
# Solo este nodo entra en el grupo "entities", por lo que solo él puede ser
# targeteado/seleccionado para skills de curación (Auto-reparación, Vínculo Vital, etc).

@warning_ignore("unused_signal")
signal debuffs_updated

var entity_id := ""
var db_id := ""
var is_dead := false
var is_healer_totem := true
var is_resource_node := false
var heal_radius := 120.0
var current_hp := 0.0
var max_hp := 500.0
var current_shield := 0.0
var max_shield := 0.0
var _display_hp := 0.0
var _display_shield := 0.0
var username := "🕯️ Espantapájaros del Oráculo"
var clan_tag := ""
var is_selected := false
var is_hovered := false
var in_strange_dimension := false
var zone := -1

var _click_area: Area2D = null
var _selection_anim := 0.0

func _ready() -> void:
	z_index = 10
	if not is_in_group("entities"):
		add_to_group("entities")
	_display_hp = current_hp
	_display_shield = current_shield
	
	# Área de colisión 2D para permitir click directo con mouse o touch
	_click_area = Area2D.new()
	_click_area.name = "ClickArea"
	_click_area.input_pickable = true
	var col = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = 42.0
	col.shape = shape
	_click_area.add_child(col)
	add_child(_click_area)
	_click_area.input_event.connect(_on_area_input_event)
	_click_area.mouse_entered.connect(func(): is_hovered = true)
	_click_area.mouse_exited.connect(func(): is_hovered = false)

func _on_area_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var main_hud = get_tree().get_first_node_in_group("main_hud")
		if is_instance_valid(main_hud) and main_hud.has_method("set_target"):
			main_hud.set_target(self)

func _process(delta: float) -> void:
	_display_hp = lerpf(_display_hp, current_hp, clampf(delta * 12.0, 0.0, 1.0))
	_display_shield = lerpf(_display_shield, current_shield, clampf(delta * 12.0, 0.0, 1.0))
	_selection_anim += delta * 3.0
	queue_redraw()

func _draw() -> void:
	# 1. Marcador base circular en el suelo
	draw_circle(Vector2.ZERO, 28.0, Color(0.2, 1.0, 0.45, 0.15))
	draw_arc(Vector2.ZERO, 28.0, 0.0, TAU, 36, Color(0.2, 1.0, 0.45, 0.75), 2.0)

	# 2. Anillo de selección cuando está targeteado
	if is_selected:
		var pulse = 1.0 + 0.08 * sin(_selection_anim * 3.0)
		var r = 36.0 * pulse
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(0.25, 1.0, 0.55, 0.95), 3.0)
		# 4 corchetes cardinales
		for i in range(4):
			var a = (float(i) / 4.0) * TAU + _selection_anim
			var p0 = Vector2(cos(a), sin(a)) * (r + 4.0)
			var p1 = Vector2(cos(a), sin(a)) * (r + 10.0)
			draw_line(p0, p1, Color(0.9, 1.0, 0.6, 0.9), 2.5)
	elif is_hovered:
		draw_arc(Vector2.ZERO, 34.0, 0.0, TAU, 36, Color(0.5, 1.0, 0.6, 0.6), 2.0)

# Proyección exacta de la posición 3D del espantapájaros al espacio 2D de pantalla
func get_visual_position() -> Vector2:
	var map = get_tree().get_first_node_in_group("map")
	if is_instance_valid(map) and map.get("sub_viewport") != null:
		var cam3d: Camera3D = map.get("camera_3d")
		var sub_vp: SubViewport = map.get("sub_viewport")
		if is_instance_valid(cam3d) and is_instance_valid(sub_vp) and sub_vp.size.x > 0 and sub_vp.size.y > 0:
			var sf: float = map.scale_factor if "scale_factor" in map else 0.02
			var cz: float = map.correction_z if "correction_z" in map else 1.41421356
			var h := 0.0
			if map.has_method("get_terrain_height_at_pos"):
				h = map.get_terrain_height_at_pos(global_position)
			# Altura del tótem en el mundo 3D (~1.8m sobre el suelo)
			var pos_3d := Vector3(global_position.x * sf, h + 1.8, global_position.y * sf * cz)
			if not cam3d.is_position_behind(pos_3d):
				var sv_pixel := cam3d.unproject_position(pos_3d)
				var container = map.get("viewport_container")
				if is_instance_valid(container):
					sv_pixel *= Vector2(container.size) / Vector2(sub_vp.size)
					sv_pixel = container.global_position + sv_pixel * Vector2(container.scale)
				else:
					var main_size := Vector2(get_viewport().get_visible_rect().size)
					sv_pixel *= main_size / Vector2(sub_vp.size)
				return get_viewport().get_canvas_transform().affine_inverse() * sv_pixel
	return global_position

func update_stats(data: Dictionary) -> void:
	if data.has("hp"):
		current_hp = float(data.get("hp", current_hp))
	if data.has("maxHp"):
		max_hp = float(data.get("maxHp", max_hp))
	if data.has("healRadius"):
		heal_radius = float(data.get("healRadius", heal_radius))
	if data.has("x"):
		global_position.x = float(data.get("x", global_position.x))
	if data.has("y"):
		global_position.y = float(data.get("y", global_position.y))
	if data.has("zone"):
		zone = int(data.get("zone", zone))

# Compatibilidad con MainHUD TargetFrame
func get_debuffs_snapshot() -> Array:
	return []

func is_in_combat() -> bool:
	return true

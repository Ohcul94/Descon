extends Node2D
class_name HealerTotemTarget

# Nodo invisible/targeteable que representa al totem verdadero del Oráculo.
# Solo este nodo entra en el grupo "entities", por lo que solo él puede ser
# targeteado/seleccionado para skills de curación.

var entity_id := ""
var db_id := ""
var is_dead := false
var is_healer_totem := true
var heal_radius := 120.0
var current_hp := 0.0
var max_hp := 500.0
var current_shield := 0.0
var max_shield := 0.0
var username := "🕯️ Espantapájaros del Oráculo"
var clan_tag := ""
var is_selected := false
var is_hovered := false
var in_strange_dimension := false
var zone := -1

func _ready() -> void:
	if not is_in_group("entities"):
		add_to_group("entities")
	print("[HealerTotemTarget] ready id=", entity_id, " pos=", global_position)

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	# Marcador visible para poder targetearlo como un aliado/player.
	draw_circle(Vector2.ZERO, 26.0, Color(0.2, 1.0, 0.45, 0.22))
	draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 48, Color(0.2, 1.0, 0.45, 0.95), 2.0)

func get_visual_position() -> Vector2:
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
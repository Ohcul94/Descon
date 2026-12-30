extends Control

const ForgedUIStyle = preload("res://scripts/ui/ForgedUIStyle.gd")

# ==============================================================================
# ForgedWindowFrame.gd - Moldura de Hierro y Bronce Envejecido
# ==============================================================================
# Inspirado en ARPGs clásicos oscuros (sin plagio):
#   - Doble moldura gruesa oscura de hierro pavonado + filete fino de bronce viejo
#   - Sombra interior que hunde la placa de obsidiana
#   - Esquinas reforzadas sobrias con marcas de forja y remaches apagados
#   - Sin amarillo chillón ni neón; nítido en cualquier resolución o tamaño
# ==============================================================================

@export var chamfer: float = 4.0
@export var show_top_crest: bool = true
@export var show_resize_hint: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.x < 24.0 or size.y < 24.0:
		return

	var r := Rect2(Vector2.ZERO, size)
	var c := minf(chamfer, minf(size.x, size.y) * 0.08)

	var iron_outer := Color(0.045, 0.040, 0.035, 0.99)
	var iron_mid := Color(0.18, 0.16, 0.13, 0.98)
	var bronze_dark := Color(0.32, 0.25, 0.16, 0.95)
	var bronze_mid := Color(0.54, 0.44, 0.27, 0.94)
	var bronze_hi := Color(0.76, 0.64, 0.42, 0.78)
	var groove_col := Color(0.015, 0.013, 0.011, 0.92)

	# 1. Sombra exterior profunda para separar el panel del mundo 3D
	var shadow_pts := _chamfer_poly(r.grow(2.5), c + 1.0)
	draw_polyline(shadow_pts, Color(0.0, 0.0, 0.0, 0.68), 5.0, true)

	# 2. Canto exterior de hierro oscuro
	var outer_pts := _chamfer_poly(r.grow(-0.5), c)
	draw_polyline(outer_pts, iron_outer, 4.0, true)

	# 3. Moldura metálica media (hierro envejecido cálido)
	var mid_pts := _chamfer_poly(r.grow(-2.5), maxf(1.5, c - 1.0))
	draw_polyline(mid_pts, iron_mid, 2.2, true)

	# 4. Filete principal de bronce envejecido (fino y elegante)
	var bronze_pts := _chamfer_poly(r.grow(-4.0), maxf(1.5, c - 1.5))
	draw_polyline(bronze_pts, bronze_mid, 1.3, true)

	# 5. Surco oscuro interior + segundo filete tenue (profundidad real de marco tallado)
	var groove_pts := _chamfer_poly(r.grow(-6.0), maxf(1.0, c - 2.0))
	draw_polyline(groove_pts, groove_col, 1.8, true)

	var inner_pts := _chamfer_poly(r.grow(-7.5), maxf(1.0, c - 2.0))
	draw_polyline(inner_pts, Color(bronze_dark.r, bronze_dark.g, bronze_dark.b, 0.55), 1.0, true)

	# 6. Luz especular muy tenue solo en el canto superior (sensación de relieve)
	draw_line(
		Vector2(c + 16.0, 4.0),
		Vector2(size.x - c - 16.0, 4.0),
		bronze_hi,
		1.0,
		true
	)

	# 7. Refuerzos tallados en las 4 esquinas
	var arm := minf(22.0, minf(size.x, size.y) * 0.12)
	_draw_corner_caps(r, c, arm, bronze_mid, bronze_hi, iron_outer)

	# 8. Remaches pequeños envejecidos en las esquinas
	var inset := 11.0
	_draw_rivet(Vector2(inset, inset), bronze_dark, bronze_hi)
	_draw_rivet(Vector2(size.x - inset, inset), bronze_dark, bronze_hi)
	_draw_rivet(Vector2(inset, size.y - inset), bronze_dark, bronze_hi)
	if not show_resize_hint:
		_draw_rivet(Vector2(size.x - inset, size.y - inset), bronze_dark, bronze_hi)
	else:
		for i in range(3):
			var off := 8.0 + float(i) * 4.5
			draw_line(
				Vector2(size.x - off - 2.0, size.y - 5.5),
				Vector2(size.x - 5.5, size.y - off - 2.0),
				Color(bronze_mid.r, bronze_mid.g, bronze_mid.b, 0.72 - float(i) * 0.14),
				1.2,
				true
			)

	# 9. Cresta central superior sobria (remate de forja)
	if show_top_crest and size.x > 160.0:
		var mx := size.x * 0.5
		var hw := minf(42.0, size.x * 0.14)
		var plate := PackedVector2Array([
			Vector2(mx - hw, 1.5),
			Vector2(mx - hw + 8.0, 6.5),
			Vector2(mx + hw - 8.0, 6.5),
			Vector2(mx + hw, 1.5)
		])
		draw_colored_polygon(plate, Color(0.09, 0.08, 0.065, 0.98))
		draw_polyline(plate, bronze_mid, 1.1, true)
		var diamond := PackedVector2Array([
			Vector2(mx, 0.8),
			Vector2(mx + 4.2, 4.0),
			Vector2(mx, 7.2),
			Vector2(mx - 4.2, 4.0)
		])
		draw_colored_polygon(diamond, bronze_dark)
		draw_polyline(diamond + PackedVector2Array([diamond[0]]), bronze_hi, 1.0, true)


func _draw_corner_caps(r: Rect2, c: float, arm: float, mid_col: Color, hi_col: Color, dark_col: Color) -> void:
	var corners := [
		[Vector2(r.position.x + 2.0, r.position.y + arm), Vector2(r.position.x + 2.0, r.position.y + c), Vector2(r.position.x + c, r.position.y + 2.0), Vector2(r.position.x + arm, r.position.y + 2.0), hi_col],
		[Vector2(r.end.x - arm, r.position.y + 2.0), Vector2(r.end.x - c, r.position.y + 2.0), Vector2(r.end.x - 2.0, r.position.y + c), Vector2(r.end.x - 2.0, r.position.y + arm), hi_col],
		[Vector2(r.position.x + 2.0, r.end.y - arm), Vector2(r.position.x + 2.0, r.end.y - c), Vector2(r.position.x + c, r.end.y - 2.0), Vector2(r.position.x + arm, r.end.y - 2.0), mid_col],
		[Vector2(r.end.x - arm, r.end.y - 2.0), Vector2(r.end.x - c, r.end.y - 2.0), Vector2(r.end.x - 2.0, r.end.y - c), Vector2(r.end.x - 2.0, r.end.y - arm), mid_col]
	]
	for cap in corners:
		var pts := PackedVector2Array([cap[0], cap[1], cap[2], cap[3]])
		draw_polyline(pts, dark_col, 4.0, true)
		draw_polyline(pts, cap[4], 1.7, true)


func _draw_rivet(pos: Vector2, body: Color, spec: Color) -> void:
	draw_circle(pos, 2.2, Color(0.02, 0.018, 0.015, 0.98))
	draw_circle(pos, 1.4, body)
	draw_circle(pos + Vector2(-0.4, -0.4), 0.55, spec)


func _chamfer_poly(r: Rect2, c: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(r.position.x + c, r.position.y),
		Vector2(r.end.x - c, r.position.y),
		Vector2(r.end.x, r.position.y + c),
		Vector2(r.end.x, r.end.y - c),
		Vector2(r.end.x - c, r.end.y),
		Vector2(r.position.x + c, r.end.y),
		Vector2(r.position.x, r.end.y - c),
		Vector2(r.position.x, r.position.y + c),
		Vector2(r.position.x + c, r.position.y)
	])

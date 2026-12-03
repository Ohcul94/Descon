extends Marker2D

# DamageText.gd (Flying Combat Text v1.10)
# Muestra números de daño/curación o íconos de habilidades/combos flotantes sin solaparse.

var hbox: HBoxContainer = HBoxContainer.new()
var icon_rect: TextureRect = TextureRect.new()
var label: Label = Label.new()
var velocity: Vector2 = Vector2(0, -350)
var duration: float = 1.6
var is_side_badge: bool = false
var action_tag: String = ""
var spawned_at_ms: int = 0

func _ready():
	spawned_at_ms = Time.get_ticks_msec()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 4)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hbox)

	icon_rect.custom_minimum_size = Vector2(26, 26)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.visible = false
	hbox.add_child(icon_rect)

	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(label)

	scale = Vector2(0.5, 0.5)
	var tw = create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector2(1.2, 1.2), 0.15).set_trans(Tween.TRANS_BACK)
	tw.tween_property(self, "modulate:a", 0.0, 0.6).set_delay(duration - 0.6)

	create_tween().tween_callback(queue_free).set_delay(duration)

func setup(p_text: String, p_color: Color = Color.WHITE, p_icon: Texture2D = null):
	if p_icon != null:
		icon_rect.texture = p_icon
		icon_rect.visible = true
		if p_text == "":
			icon_rect.custom_minimum_size = Vector2(30, 30)
		else:
			icon_rect.custom_minimum_size = Vector2(24, 24)
	else:
		icon_rect.visible = false

	label.text = p_text
	label.modulate = p_color
	label.visible = (p_text != "")
	_recenter()

func update_badge(p_text: String, p_color: Color):
	label.text = p_text
	label.modulate = p_color
	label.visible = (p_text != "")
	if icon_rect.visible:
		icon_rect.custom_minimum_size = Vector2(30, 30) if p_text == "" else Vector2(24, 24)
	_recenter()

func _recenter():
	hbox.reset_size()
	hbox.position = -hbox.size / 2.0

func _process(p_delta):
	position += velocity * p_delta
	velocity.y *= 0.92

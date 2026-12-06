extends Marker2D

# DamageText.gd (Flying Combat Text AAA v1.20 — Zero-Tween + Object Pooling)
# Muestra números de daño/curación o íconos de skill/combo con mini-badge de stacks
# sin solapamientos y con cero asignaciones repetidas para combates masivos (20v20).

const MAX_POOL_SIZE: int = 80
static var _free_pool: Array = []

var hbox: HBoxContainer = HBoxContainer.new()
var icon_wrap: Control = Control.new()
var icon_frame: Panel = Panel.new()
var icon_rect: TextureRect = TextureRect.new()
var stack_badge_bg: PanelContainer = PanelContainer.new()
var stack_badge_lbl: Label = Label.new()
var label: Label = Label.new()

var velocity: Vector2 = Vector2(0, -350)
var gravity_y: float = 0.0
var drag_x: float = 0.94
var drag_y: float = 0.92
var duration: float = 1.6
var elapsed: float = 0.0
var peak_scale: float = 1.2
var _nodes_built: bool = false
var _frame_sb: StyleBoxFlat = null
var _badge_sb: StyleBoxFlat = null

var is_side_badge: bool = false
var action_tag: String = ""
var spawned_at_ms: int = 0
var numeric_accum: int = 0
var numeric_prefix: String = ""
var is_coalescable_heal: bool = false

static func acquire(dt_script: Script) -> Marker2D:
	while not _free_pool.is_empty():
		var cached = _free_pool.pop_back()
		if is_instance_valid(cached):
			return cached
	var node = Marker2D.new()
	node.set_script(dt_script)
	return node

func _ready():
	_ensure_nodes_built()

func _ensure_nodes_built():
	if _nodes_built:
		return
	_nodes_built = true

	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 4)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hbox)

	icon_wrap.custom_minimum_size = Vector2(28, 28)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.visible = false
	hbox.add_child(icon_wrap)

	_frame_sb = StyleBoxFlat.new()
	_frame_sb.bg_color = Color(0.05, 0.07, 0.12, 0.72)
	_frame_sb.border_width_left = 1
	_frame_sb.border_width_top = 1
	_frame_sb.border_width_right = 1
	_frame_sb.border_width_bottom = 1
	_frame_sb.border_color = Color(1.0, 1.0, 1.0, 0.35)
	_frame_sb.set_corner_radius_all(5)

	icon_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_frame.add_theme_stylebox_override("panel", _frame_sb)
	icon_wrap.add_child(icon_frame)

	icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_rect.offset_left = 2
	icon_rect.offset_top = 2
	icon_rect.offset_right = -2
	icon_rect.offset_bottom = -2
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(icon_rect)

	_badge_sb = StyleBoxFlat.new()
	_badge_sb.bg_color = Color(0.03, 0.05, 0.1, 0.92)
	_badge_sb.border_width_left = 1
	_badge_sb.border_width_top = 1
	_badge_sb.border_width_right = 1
	_badge_sb.border_width_bottom = 1
	_badge_sb.border_color = Color(1.0, 1.0, 1.0, 0.45)
	_badge_sb.set_corner_radius_all(4)
	_badge_sb.content_margin_left = 3
	_badge_sb.content_margin_right = 3
	_badge_sb.content_margin_top = 0
	_badge_sb.content_margin_bottom = 0

	stack_badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack_badge_bg.add_theme_stylebox_override("panel", _badge_sb)
	stack_badge_bg.position = Vector2(12, -6)
	stack_badge_bg.visible = false
	icon_wrap.add_child(stack_badge_bg)

	stack_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stack_badge_lbl.add_theme_font_size_override("font_size", 10)
	stack_badge_lbl.add_theme_constant_override("outline_size", 3)
	stack_badge_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	stack_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack_badge_bg.add_child(stack_badge_lbl)

	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(label)

func setup(p_text: String, p_color: Color = Color.WHITE, p_icon: Texture2D = null, p_stacks: int = 0, p_is_max: bool = false):
	_ensure_nodes_built()
	spawned_at_ms = Time.get_ticks_msec()
	elapsed = 0.0
	velocity = Vector2(0, -350)
	gravity_y = 0.0
	drag_x = 0.94
	drag_y = 0.92
	numeric_accum = 0
	numeric_prefix = ""
	is_coalescable_heal = false
	duration = 1.65 if p_is_max else 1.55
	peak_scale = 1.38 if p_is_max else 1.2
	scale = Vector2(0.55, 0.55)
	modulate = Color(1.0, 1.0, 1.0, 1.0)
	visible = true
	set_process(true)
	label.add_theme_font_size_override("font_size", 24)

	_apply_visual_content(p_text, p_color, p_icon, p_stacks, p_is_max)

func configure_motion(p_velocity: Vector2, p_duration: float = -1.0, p_font_size: int = 24, p_gravity_y: float = 0.0, p_drag_x: float = 0.94, p_drag_y: float = 0.92, p_peak_scale: float = -1.0):
	velocity = p_velocity
	gravity_y = p_gravity_y
	drag_x = p_drag_x
	drag_y = p_drag_y
	if p_duration > 0.0:
		duration = p_duration
	if p_peak_scale > 0.0:
		peak_scale = p_peak_scale
	if p_font_size > 0:
		label.add_theme_font_size_override("font_size", p_font_size)
		_recenter()

func accumulate_value(p_delta_val: int):
	numeric_accum += p_delta_val
	label.text = numeric_prefix + str(numeric_accum)
	elapsed = minf(elapsed, 0.04)
	_recenter()

func update_badge(p_text: String, p_color: Color, p_stacks: int = 0, p_is_max: bool = false):
	_ensure_nodes_built()
	if p_is_max:
		peak_scale = 1.38
		duration = 1.65
		elapsed = minf(elapsed, 0.05)
	_apply_visual_content(p_text, p_color, icon_rect.texture, p_stacks, p_is_max)

func _apply_visual_content(p_text: String, p_color: Color, p_icon: Texture2D, p_stacks: int, p_is_max: bool):
	if p_icon != null:
		icon_rect.texture = p_icon
		icon_wrap.visible = true
		var sz = Vector2(30, 30) if p_text == "" else Vector2(26, 26)
		icon_wrap.custom_minimum_size = sz
		icon_wrap.size = sz

		if _frame_sb:
			if p_is_max:
				_frame_sb.border_color = Color(1.0, 0.85, 0.2, 1.0)
				_frame_sb.border_width_left = 2
				_frame_sb.border_width_top = 2
				_frame_sb.border_width_right = 2
				_frame_sb.border_width_bottom = 2
			else:
				_frame_sb.border_color = Color(p_color.r, p_color.g, p_color.b, 0.7) if is_side_badge else Color(1.0, 1.0, 1.0, 0.35)
				_frame_sb.border_width_left = 1
				_frame_sb.border_width_top = 1
				_frame_sb.border_width_right = 1
				_frame_sb.border_width_bottom = 1

		if p_stacks > 0:
			stack_badge_lbl.text = ("★%d" % p_stacks) if p_is_max else ("×%d" % p_stacks)
			stack_badge_lbl.modulate = Color(1.0, 0.86, 0.25) if p_is_max else Color(0.92, 0.96, 1.0)
			if _badge_sb:
				_badge_sb.border_color = Color(1.0, 0.85, 0.2, 0.95) if p_is_max else Color(p_color.r, p_color.g, p_color.b, 0.75)
			stack_badge_bg.visible = true
			stack_badge_bg.reset_size()
			stack_badge_bg.position = Vector2(sz.x - stack_badge_bg.size.x + 5.0, -6.0)
		else:
			stack_badge_bg.visible = false
	else:
		icon_wrap.visible = false
		stack_badge_bg.visible = false

	label.text = p_text
	label.modulate = p_color
	label.visible = (p_text != "")
	_recenter()

func _recenter():
	hbox.reset_size()
	hbox.position = -hbox.size / 2.0

func _recycle():
	set_process(false)
	visible = false
	is_side_badge = false
	action_tag = ""
	gravity_y = 0.0
	drag_x = 0.94
	drag_y = 0.92
	numeric_accum = 0
	numeric_prefix = ""
	is_coalescable_heal = false
	if get_parent():
		get_parent().remove_child(self)
	if _free_pool.size() < MAX_POOL_SIZE:
		_free_pool.append(self)
	else:
		queue_free()

func _process(p_delta):
	elapsed += p_delta
	if elapsed >= duration:
		_recycle()
		return

	position += velocity * p_delta
	if gravity_y != 0.0:
		velocity.y += gravity_y * p_delta
	else:
		velocity.y *= pow(drag_y, p_delta * 60.0)
	velocity.x *= pow(drag_x, p_delta * 60.0)

	# Curva pop-out sin Tween: 0..0.14s sube hasta peak_scale, 0.14..0.28s asienta a 1.0
	if elapsed < 0.14:
		var t = elapsed / 0.14
		var ease_t = 1.0 - pow(1.0 - t, 2.0)
		var sc = lerpf(0.55, peak_scale, ease_t)
		scale = Vector2(sc, sc)
	elif elapsed < 0.28:
		var t2 = (elapsed - 0.14) / 0.14
		var sc2 = lerpf(peak_scale, 1.0, t2)
		scale = Vector2(sc2, sc2)
	elif scale.x != 1.0:
		scale = Vector2.ONE

	# Fade-out suave en el tramo final proporcional a la duración
	var fade_len = minf(0.55, duration * 0.42)
	var fade_start = duration - fade_len
	if elapsed >= fade_start:
		modulate.a = clampf(1.0 - ((elapsed - fade_start) / maxf(0.01, fade_len)), 0.0, 1.0)

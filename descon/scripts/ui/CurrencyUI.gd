extends RefCounted

# CurrencyUI.gd — Componente visual unificado para monedas (HUBS / OHCU) en todo el cliente.
# Muestra únicamente el ícono + cantidad y revela el nombre de la moneda al pasar el mouse o hacer click.

const StatColors = preload("res://scripts/ui/StatColors.gd")
const ForgedUIStyle = preload("res://scripts/ui/ForgedUIStyle.gd")

const CURRENCIES := {
	"hubs": {
		"name": "HUBS",
		"icon": "🟡",
		"tex": "res://assets/UI/icon_currency_hubs.png",
		"color": StatColors.HUBS,
	},
	"ohcu": {
		"name": "OHCU",
		"icon": "💎",
		"tex": "res://assets/UI/icon_currency_ohcu.png",
		"color": StatColors.OHCU,
	},
}

const TOOLTIP_LAYER_NAME := "CurrencyTooltipLayer"


static func normalize_currency(currency_id: String) -> String:
	var k := currency_id.strip_edges().to_lower()
	if k in ["ohc", "ohcu", "ohculiano", "ohculianos"]:
		return "ohcu"
	return "hubs"


static func get_currency_name(currency_id: String) -> String:
	var cid := normalize_currency(currency_id)
	return str(CURRENCIES[cid]["name"])


static func get_currency_icon(currency_id: String) -> String:
	var cid := normalize_currency(currency_id)
	return str(CURRENCIES[cid]["icon"])


static func get_currency_color(currency_id: String) -> Color:
	var cid := normalize_currency(currency_id)
	return CURRENCIES[cid]["color"]


static func format_number(value: int) -> String:
	var is_neg := value < 0
	var s := str(abs(value))
	var res := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		res = s[i] + res
		c += 1
		if c == 3 and i != 0:
			res = "." + res
			c = 0
	return ("-" + res) if is_neg else res


static func get_currency_texture(currency_id: String) -> Texture2D:
	var cid := normalize_currency(currency_id)
	return ForgedUIStyle.get_texture(str(CURRENCIES[cid].get("tex", "")))


static func _make_currency_icon_node(currency_id: String, font_size: int) -> Control:
	var tex := get_currency_texture(currency_id)
	if tex != null:
		var sz := clampf(float(font_size) + 5.0, 14.0, 24.0)
		var tr := TextureRect.new()
		tr.name = "IconTex"
		tr.texture = tex
		tr.custom_minimum_size = Vector2(sz, sz)
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return tr
	var icon_lbl := Label.new()
	icon_lbl.name = "IconLabel"
	icon_lbl.text = get_currency_icon(currency_id)
	icon_lbl.add_theme_font_size_override("font_size", font_size)
	icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon_lbl


static func _make_badge_style(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.036, 0.033, 0.029, 0.94)
	sb.border_color = Color(lerpf(0.56, accent.r, 0.45), lerpf(0.45, accent.g, 0.45), lerpf(0.28, accent.b, 0.45), 0.85)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 1)
	sb.content_margin_left = 7
	sb.content_margin_right = 9
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


static func create_badge(
	currency_id: String,
	amount: int,
	font_size: int = 11,
	prefix: String = "",
	enable_click: bool = true
) -> HBoxContainer:
	var cid := normalize_currency(currency_id)
	var accent := get_currency_color(cid)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 0)
	hb.set_meta("currency_id", cid)
	hb.set_meta("currency_prefix", prefix)
	hb.set_meta("currency_amount", amount)

	var pill := PanelContainer.new()
	pill.name = "Pill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _make_badge_style(accent))
	hb.add_child(pill)

	var inner := HBoxContainer.new()
	inner.name = "Inner"
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_theme_constant_override("separation", 4 if font_size >= 13 else 3)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(inner)

	inner.add_child(_make_currency_icon_node(cid, font_size))

	var amount_lbl := Label.new()
	amount_lbl.name = "AmountLabel"
	amount_lbl.text = prefix + format_number(amount)
	amount_lbl.theme_type_variation = &"ForgedValue"
	amount_lbl.add_theme_font_size_override("font_size", font_size)
	amount_lbl.add_theme_color_override("font_color", accent)
	amount_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	amount_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(amount_lbl)

	attach_tooltip(hb, cid, enable_click)
	return hb


static func update_badge(
	badge: Control,
	amount: int,
	currency_id: String = "",
	prefix_override: Variant = null,
	color_override: Color = Color(-1.0, -1.0, -1.0)
) -> void:
	if not is_instance_valid(badge):
		return

	var cid := str(badge.get_meta("currency_id", "hubs"))
	if currency_id != "":
		cid = normalize_currency(currency_id)
		badge.set_meta("currency_id", cid)
		badge.set_meta("currency_tooltip_text", get_currency_name(cid))
		badge.set_meta("currency_tooltip_color", get_currency_color(cid))
		badge.tooltip_text = get_currency_name(cid)
		var icon_tex_node := badge.find_child("IconTex", true, false) as TextureRect
		if is_instance_valid(icon_tex_node):
			var new_tex := get_currency_texture(cid)
			if new_tex != null:
				icon_tex_node.texture = new_tex
		var icon_lbl := badge.find_child("IconLabel", true, false) as Label
		if is_instance_valid(icon_lbl):
			icon_lbl.text = get_currency_icon(cid)

	var eff_prefix := str(badge.get_meta("currency_prefix", ""))
	if prefix_override != null:
		eff_prefix = str(prefix_override)
		badge.set_meta("currency_prefix", eff_prefix)

	badge.set_meta("currency_amount", amount)

	var col := color_override if color_override.r >= 0.0 else get_currency_color(cid)
	var amount_lbl := badge.find_child("AmountLabel", true, false) as Label
	if is_instance_valid(amount_lbl):
		amount_lbl.text = eff_prefix + format_number(amount)
		amount_lbl.add_theme_color_override("font_color", col)
	var pill := badge.get_node_or_null("Pill") as PanelContainer
	if is_instance_valid(pill):
		pill.add_theme_stylebox_override("panel", _make_badge_style(col))


static func setup_currency_button(
	btn: Button,
	currency_id: String,
	amount: int,
	font_size: int = 11,
	leading_text: String = "",
	trailing_text: String = "",
	prefix: String = ""
) -> void:
	setup_multi_currency_button(
		btn,
		[{"currency": currency_id, "amount": amount, "prefix": prefix}],
		font_size,
		leading_text,
		trailing_text
	)


static func setup_multi_currency_button(
	btn: Button,
	entries: Array,
	font_size: int = 11,
	leading_text: String = "",
	trailing_text: String = ""
) -> void:
	if not is_instance_valid(btn):
		return

	for child in btn.get_children():
		if child.has_meta("currency_btn_content"):
			btn.remove_child(child)
			child.queue_free()

	btn.text = ""

	var center := CenterContainer.new()
	center.set_meta("currency_btn_content", true)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(center)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 6)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(hbox)

	if leading_text != "":
		var lead_lbl := Label.new()
		lead_lbl.text = leading_text
		lead_lbl.add_theme_font_size_override("font_size", font_size)
		lead_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lead_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(lead_lbl)

	var tooltip_names: Array[String] = []
	var primary_cid := "hubs"

	for i in range(entries.size()):
		var e: Dictionary = entries[i]
		var cid := normalize_currency(str(e.get("currency", "hubs")))
		if i == 0:
			primary_cid = cid
		var cname := get_currency_name(cid)
		if not tooltip_names.has(cname):
			tooltip_names.append(cname)

		if i > 0:
			var plus_lbl := Label.new()
			plus_lbl.text = "+"
			plus_lbl.add_theme_font_size_override("font_size", font_size)
			plus_lbl.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
			plus_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			plus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(plus_lbl)

		var pair := HBoxContainer.new()
		pair.alignment = BoxContainer.ALIGNMENT_CENTER
		pair.add_theme_constant_override("separation", 3)
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(pair)

		pair.add_child(_make_currency_icon_node(cid, font_size))

		var amt_lbl := Label.new()
		amt_lbl.text = str(e.get("prefix", "")) + format_number(int(e.get("amount", 0)))
		amt_lbl.theme_type_variation = &"ForgedValue"
		amt_lbl.add_theme_font_size_override("font_size", font_size)
		amt_lbl.add_theme_color_override("font_color", get_currency_color(cid))
		amt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		amt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(amt_lbl)

	if trailing_text != "":
		var trail_lbl := Label.new()
		trail_lbl.text = trailing_text
		trail_lbl.add_theme_font_size_override("font_size", font_size)
		trail_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		trail_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(trail_lbl)

	var min_s := hbox.get_combined_minimum_size()
	btn.custom_minimum_size = Vector2(
		max(btn.custom_minimum_size.x, min_s.x + 20.0),
		max(btn.custom_minimum_size.y, min_s.y + 10.0)
	)

	var combined_name := " / ".join(tooltip_names) if tooltip_names.size() > 0 else get_currency_name(primary_cid)
	attach_tooltip_text(btn, combined_name, get_currency_color(primary_cid), false)


static func attach_tooltip(target: Control, currency_id: String, enable_click: bool = true) -> void:
	var cid := normalize_currency(currency_id)
	attach_tooltip_text(target, get_currency_name(cid), get_currency_color(cid), enable_click)


static func attach_tooltip_text(
	target: Control,
	label_text: String,
	accent_color: Color,
	enable_click: bool = true
) -> void:
	if not is_instance_valid(target):
		return

	target.tooltip_text = label_text
	target.set_meta("currency_tooltip_text", label_text)
	target.set_meta("currency_tooltip_color", accent_color)
	if enable_click:
		target.mouse_filter = Control.MOUSE_FILTER_STOP
		target.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	if target.has_meta("currency_tooltip_connected"):
		return
	target.set_meta("currency_tooltip_connected", true)

	target.mouse_entered.connect(func():
		if is_instance_valid(target):
			show_tooltip_for(
				target,
				str(target.get_meta("currency_tooltip_text", label_text)),
				target.get_meta("currency_tooltip_color", accent_color),
				false
			)
	)

	target.mouse_exited.connect(func():
		hide_tooltip_if_target(target, false)
	)

	if enable_click:
		target.gui_input.connect(func(event: InputEvent):
			var is_left_click: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
			var is_touch: bool = (event is InputEventScreenTouch and event.pressed)
			if is_left_click or is_touch:
				toggle_tooltip_for(
					target,
					str(target.get_meta("currency_tooltip_text", label_text)),
					target.get_meta("currency_tooltip_color", accent_color)
				)
				target.accept_event()
		)


static func show_tooltip_for(target: Control, text: String, accent_color: Color, from_click: bool = false) -> void:
	var layer := _ensure_tooltip_layer()
	if not is_instance_valid(layer):
		return
	layer.show_for(target, text, accent_color, from_click)


static func toggle_tooltip_for(target: Control, text: String, accent_color: Color) -> void:
	var layer := _ensure_tooltip_layer()
	if not is_instance_valid(layer):
		return
	layer.toggle_for(target, text, accent_color)


static func show_tooltip_at_rect(owner: Control, global_rect: Rect2, text: String, accent_color: Color, from_click: bool = false) -> void:
	var layer := _ensure_tooltip_layer()
	if not is_instance_valid(layer):
		return
	layer.show_for(owner, text, accent_color, from_click, global_rect)


static func toggle_tooltip_at_rect(owner: Control, global_rect: Rect2, text: String, accent_color: Color) -> void:
	var layer := _ensure_tooltip_layer()
	if not is_instance_valid(layer):
		return
	layer.toggle_for(owner, text, accent_color, global_rect)


static func hide_tooltip_if_target(target: Control, force: bool = false) -> void:
	var layer := _get_tooltip_layer()
	if is_instance_valid(layer):
		layer.hide_if_target(target, force)


static func hide_tooltip() -> void:
	var layer := _get_tooltip_layer()
	if is_instance_valid(layer):
		layer.hide_tooltip()


static func _get_tooltip_layer() -> Node:
	var ml := Engine.get_main_loop()
	if not (ml is SceneTree):
		return null
	var root := (ml as SceneTree).root
	if not is_instance_valid(root):
		return null
	return root.get_node_or_null(TOOLTIP_LAYER_NAME)


static func _ensure_tooltip_layer() -> Node:
	var existing := _get_tooltip_layer()
	if is_instance_valid(existing):
		return existing

	var ml := Engine.get_main_loop()
	if not (ml is SceneTree):
		return null
	var root := (ml as SceneTree).root
	if not is_instance_valid(root):
		return null

	var layer := CurrencyTooltipLayer.new()
	layer.name = TOOLTIP_LAYER_NAME
	root.add_child(layer)
	return layer


class CurrencyTooltipLayer extends CanvasLayer:
	var panel: PanelContainer = null
	var lbl: Label = null
	var current_target: Control = null
	var custom_global_rect: Rect2 = Rect2()
	var has_custom_rect: bool = false
	var is_pinned_by_click: bool = false
	var click_expire_time_ms: int = 0

	func _init() -> void:
		layer = 128

	func _ready() -> void:
		panel = PanelContainer.new()
		panel.visible = false
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(panel)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_top", 4)
		margin.add_theme_constant_override("margin_bottom", 4)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(margin)

		lbl = Label.new()
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(lbl)

	func show_for(target: Control, text: String, accent_color: Color, from_click: bool, override_rect: Rect2 = Rect2()) -> void:
		if not is_instance_valid(target) or not is_instance_valid(panel) or not is_instance_valid(lbl):
			return
		current_target = target
		has_custom_rect = (override_rect.size.x > 0.0 and override_rect.size.y > 0.0)
		custom_global_rect = override_rect
		is_pinned_by_click = from_click
		if from_click:
			click_expire_time_ms = Time.get_ticks_msec() + 2200

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.036, 0.033, 0.029, 0.97)
		sb.border_width_left = 1
		sb.border_width_top = 2
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.85)
		sb.set_corner_radius_all(3)
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
		sb.shadow_size = 10
		panel.add_theme_stylebox_override("panel", sb)

		lbl.text = text
		lbl.add_theme_color_override("font_color", accent_color)

		panel.visible = true
		panel.reset_size()
		_reposition()

	func toggle_for(target: Control, text: String, accent_color: Color, override_rect: Rect2 = Rect2()) -> void:
		var same_rect := true
		if override_rect.size.x > 0.0:
			same_rect = has_custom_rect and custom_global_rect.is_equal_approx(override_rect)
		if is_instance_valid(panel) and panel.visible and current_target == target and is_pinned_by_click and same_rect:
			hide_tooltip()
		else:
			show_for(target, text, accent_color, true, override_rect)

	func hide_if_target(target: Control, force: bool) -> void:
		if current_target != target:
			return
		if is_pinned_by_click and not force:
			return
		hide_tooltip()

	func hide_tooltip() -> void:
		if is_instance_valid(panel):
			panel.visible = false
		current_target = null
		has_custom_rect = false
		custom_global_rect = Rect2()
		is_pinned_by_click = false

	func _reposition() -> void:
		if not is_instance_valid(panel) or not is_instance_valid(current_target):
			return
		var vp := get_viewport()
		if not vp:
			return
		var vp_rect := vp.get_visible_rect()
		var target_rect := custom_global_rect if has_custom_rect else current_target.get_global_rect()
		var p_size := panel.get_combined_minimum_size()
		panel.size = p_size

		var x := target_rect.position.x + (target_rect.size.x - p_size.x) * 0.5
		var y := target_rect.position.y - p_size.y - 6.0
		if y < vp_rect.position.y + 4.0:
			y = target_rect.end.y + 6.0

		x = clampf(x, vp_rect.position.x + 4.0, vp_rect.end.x - p_size.x - 4.0)
		y = clampf(y, vp_rect.position.y + 4.0, vp_rect.end.y - p_size.y - 4.0)
		panel.position = Vector2(x, y)

	func _process(_delta: float) -> void:
		if not is_instance_valid(panel) or not panel.visible:
			return
		if not is_instance_valid(current_target) or not current_target.is_visible_in_tree():
			hide_tooltip()
			return
		if is_pinned_by_click and Time.get_ticks_msec() >= click_expire_time_ms:
			hide_tooltip()
			return
		_reposition()

	func _input(event: InputEvent) -> void:
		if not is_instance_valid(panel) or not panel.visible or not is_pinned_by_click:
			return
		var is_press: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)
		if is_press and is_instance_valid(current_target):
			var ev_pos := Vector2.ZERO
			if "global_position" in event:
				ev_pos = event.global_position
			elif "position" in event:
				ev_pos = event.position
			var active_rect := custom_global_rect if has_custom_rect else current_target.get_global_rect()
			if not active_rect.has_point(ev_pos):
				hide_tooltip()

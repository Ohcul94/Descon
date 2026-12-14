extends CanvasLayer
class_name TutorialGuideUI

# ==============================================================================
# TutorialGuideUI.gd - Guía de Juego con Mascota 3D y Diálogos Data-Driven
# - Diseño compacto estilo Aerospace Tactical Glass (misma estética que el juego).
# - Mascota 3D alineada arriba a la izquierda, justo al lado del texto, sin
#   espacios vacíos.
# - RichTextLabel con barra de scroll para textos largos sin recortar contenido.
# - Botón ✕ en cabecera para cerrar en cualquier momento si no desea verlo,
#   y botón "Saltar" habilitado a partir del segundo configurado (2s).
# - Triggers estrictos: pasos interactivos bloquean "Siguiente" hasta cumplir
#   la acción real con los controles reales del juego.
# - Respeta regla v421.0: desactiva AnimationPlayer en SubViewport.
# ==============================================================================

const TYPEWRITER_CHARS_PER_SEC: float = 55.0
const SKIP_FALLBACK_SECONDS: float = 2.0

var _root: Control = null
var _panel: PanelContainer = null
var _highlight_rect: Panel = null

var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _model_holder: Node3D = null
var _camera_3d: Camera3D = null

var _companion_name_lbl: Label = null
var _companion_role_lbl: Label = null
var _step_counter_lbl: Label = null
var _close_btn: Button = null
var _step_title_lbl: Label = null
var _dialogue_lbl: RichTextLabel = null
var _objective_lbl: Label = null
var _skip_btn: Button = null
var _next_btn: Button = null

var _is_active: bool = false
var _steps: Array = []
var _current_index: int = 0
var _elapsed_total: float = 0.0
var _step_elapsed: float = 0.0
var _skip_delay: float = SKIP_FALLBACK_SECONDS

var _full_text: String = ""
var _visible_chars_float: float = 0.0
var _text_finished: bool = false

var _current_emotion: String = "neutral"
var _current_loaded_glb: String = ""
var _base_model_scale: float = 1.0
var _base_model_rot_y: float = 0.0
var _base_model_offset_y: float = 0.0

var _move_start_pos: Vector2 = Vector2.ZERO
var _move_tracking_ready: bool = false
var _step_completed_auto: bool = false
var _auto_advance_timer: float = 0.0
var _hud_ref: Node = null


func _ready() -> void:
	layer = 95
	visible = false
	_build_ui()
	_connect_signals()


func _exit_tree() -> void:
	_disconnect_signals()


func _connect_signals() -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm):
		if nm.has_signal("config_updated") and not nm.config_updated.is_connected(_on_config_updated):
			nm.config_updated.connect(_on_config_updated)
		if nm.has_signal("admin_config_updated") and not nm.admin_config_updated.is_connected(_on_config_updated):
			nm.admin_config_updated.connect(_on_config_updated)
		if nm.has_signal("player_fired") and not nm.player_fired.is_connected(_on_network_player_fired):
			nm.player_fired.connect(_on_network_player_fired)
		if nm.has_signal("basic_attack_performed") and not nm.basic_attack_performed.is_connected(_on_network_player_fired):
			nm.basic_attack_performed.connect(_on_network_player_fired)
		if nm.has_signal("remote_skill_used") and not nm.remote_skill_used.is_connected(_on_network_skill_used):
			nm.remote_skill_used.connect(_on_network_skill_used)

	var vp := get_viewport()
	if is_instance_valid(vp) and not vp.size_changed.is_connected(_layout_panel):
		vp.size_changed.connect(_layout_panel)


func _disconnect_signals() -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm):
		if nm.has_signal("config_updated") and nm.config_updated.is_connected(_on_config_updated):
			nm.config_updated.disconnect(_on_config_updated)
		if nm.has_signal("admin_config_updated") and nm.admin_config_updated.is_connected(_on_config_updated):
			nm.admin_config_updated.disconnect(_on_config_updated)
		if nm.has_signal("player_fired") and nm.player_fired.is_connected(_on_network_player_fired):
			nm.player_fired.disconnect(_on_network_player_fired)
		if nm.has_signal("basic_attack_performed") and nm.basic_attack_performed.is_connected(_on_network_player_fired):
			nm.basic_attack_performed.disconnect(_on_network_player_fired)
		if nm.has_signal("remote_skill_used") and nm.remote_skill_used.is_connected(_on_network_skill_used):
			nm.remote_skill_used.disconnect(_on_network_skill_used)

	var vp := get_viewport()
	if is_instance_valid(vp) and vp.size_changed.is_connected(_layout_panel):
		vp.size_changed.disconnect(_layout_panel)


func set_hud_ref(hud: Node) -> void:
	_hud_ref = hud


func try_start_on_login() -> void:
	var cfg := _get_tutorial_config()
	if not bool(cfg.get("enabled", true)):
		return
	if not bool(cfg.get("showOnFirstLogin", true)):
		return

	var nm = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm) and typeof(nm.current_user_data) == TYPE_DICTIONARY:
		var gd_raw = nm.current_user_data.get("gameData", {})
		if typeof(gd_raw) == TYPE_DICTIONARY:
			var tut_raw = gd_raw.get("tutorial", {})
			if typeof(tut_raw) == TYPE_DICTIONARY and bool(tut_raw.get("completed", false)):
				return
			var start_idx: int = 0
			if typeof(tut_raw) == TYPE_DICTIONARY:
				start_idx = int(tut_raw.get("lastStepIndex", 0))
			start_tutorial(start_idx, false)
			return

	start_tutorial(0, false)


func start_tutorial(start_index: int = 0, is_replay: bool = false) -> void:
	var cfg := _get_tutorial_config()
	if not bool(cfg.get("enabled", true)):
		return

	var raw_steps = cfg.get("steps", [])
	if typeof(raw_steps) != TYPE_ARRAY or raw_steps.is_empty():
		return

	_steps = raw_steps.duplicate(true)
	_current_index = clampi(start_index, 0, _steps.size() - 1)
	_elapsed_total = 0.0
	_skip_delay = maxf(0.0, float(cfg.get("skipDelaySeconds", SKIP_FALLBACK_SECONDS)))
	_is_active = true
	visible = true

	if is_replay:
		_send_tutorial_update("reset", 0)

	_apply_companion_metadata(cfg)
	_load_companion_model(cfg)
	_show_step(_current_index)
	call_deferred("_layout_panel")


func notify_tutorial_event(event_name: String) -> void:
	if not _is_active or _steps.is_empty() or _current_index >= _steps.size():
		return
	var step: Dictionary = _steps[_current_index]
	var trig: String = str(step.get("trigger", "manual_next"))
	if trig == event_name and not _step_completed_auto:
		_mark_step_objective_completed()


func _get_tutorial_config() -> Dictionary:
	var constants = get_node_or_null("/root/Constants")
	if is_instance_valid(constants) and "TUTORIAL_CONFIG" in constants:
		var tc = constants.TUTORIAL_CONFIG
		if typeof(tc) == TYPE_DICTIONARY and not tc.is_empty():
			return tc
	var nm = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm) and typeof(nm.current_user_data) == TYPE_DICTIONARY:
		var ac = nm.current_user_data.get("adminConfig", {})
		if typeof(ac) == TYPE_DICTIONARY and ac.has("tutorialConfig") and typeof(ac["tutorialConfig"]) == TYPE_DICTIONARY:
			return ac["tutorialConfig"]
	return {}


func _on_config_updated(_cfg = {}) -> void:
	if not _is_active:
		return
	var cfg := _get_tutorial_config()
	if not bool(cfg.get("enabled", true)):
		_close_tutorial()
		return
	_skip_delay = maxf(0.0, float(cfg.get("skipDelaySeconds", SKIP_FALLBACK_SECONDS)))
	_apply_companion_metadata(cfg)
	_load_companion_model(cfg)


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "TutorialRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Marco resaltador de HUD (no bloquea clics del usuario)
	_highlight_rect = Panel.new()
	_highlight_rect.name = "HudHighlight"
	_highlight_rect.visible = false
	_highlight_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hl_style := StyleBoxFlat.new()
	hl_style.bg_color = Color(0.0, 0.85, 1.0, 0.08)
	hl_style.border_color = Color(0.0, 0.9, 1.0, 0.95)
	hl_style.set_border_width_all(3)
	hl_style.set_corner_radius_all(8)
	_highlight_rect.add_theme_stylebox_override("panel", hl_style)
	_root.add_child(_highlight_rect)

	# Panel compacto estilo Aerospace Tactical Glass (igual a las ventanas del juego)
	_panel = PanelContainer.new()
	_panel.name = "DialoguePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.012, 0.022, 0.038, 0.96)
	panel_style.border_color = Color(0.0, 0.85, 1.0, 0.82)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(8)
	panel_style.corner_detail = 12
	panel_style.anti_aliasing = true
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	panel_style.shadow_size = 10
	_panel.add_theme_stylebox_override("panel", panel_style)
	_root.add_child(_panel)

	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_left", 10)
	outer_margin.add_theme_constant_override("margin_right", 10)
	outer_margin.add_theme_constant_override("margin_top", 8)
	outer_margin.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(outer_margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 6)
	main_vbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	outer_margin.add_child(main_vbox)

	# --- Cabecera táctica con nombre, paso y botón ✕ estilo Descon ---
	var header_bar := PanelContainer.new()
	header_bar.custom_minimum_size = Vector2(0, 26)
	var sb_header := StyleBoxFlat.new()
	sb_header.bg_color = Color(0.01, 0.05, 0.09, 0.9)
	sb_header.border_width_bottom = 1
	sb_header.border_color = Color(0.2, 0.8, 1.0, 0.45)
	sb_header.corner_radius_top_left = 5
	sb_header.corner_radius_top_right = 5
	header_bar.add_theme_stylebox_override("panel", sb_header)
	main_vbox.add_child(header_bar)

	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 6)
	header_margin.add_theme_constant_override("margin_right", 4)
	header_margin.add_theme_constant_override("margin_top", 2)
	header_margin.add_theme_constant_override("margin_bottom", 2)
	header_bar.add_child(header_margin)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 6)
	header_margin.add_child(header_row)

	_companion_name_lbl = Label.new()
	_companion_name_lbl.text = "K.O.B.I."
	_companion_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_companion_name_lbl.add_theme_color_override("font_color", Color(0.05, 0.9, 1.0))
	_companion_name_lbl.add_theme_font_size_override("font_size", 12)
	header_row.add_child(_companion_name_lbl)

	_companion_role_lbl = Label.new()
	_companion_role_lbl.text = "· Asistente"
	_companion_role_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_companion_role_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_companion_role_lbl.clip_text = true
	_companion_role_lbl.add_theme_color_override("font_color", Color(0.62, 0.75, 0.88))
	_companion_role_lbl.add_theme_font_size_override("font_size", 10)
	header_row.add_child(_companion_role_lbl)

	_step_counter_lbl = Label.new()
	_step_counter_lbl.text = "1 / 1"
	_step_counter_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_step_counter_lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.28))
	_step_counter_lbl.add_theme_font_size_override("font_size", 10)
	header_row.add_child(_step_counter_lbl)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = " ✕ "
	_close_btn.tooltip_text = "Cerrar guía (no volver a mostrar)"
	_close_btn.custom_minimum_size = Vector2(26, 22)
	_close_btn.add_theme_font_size_override("font_size", 11)
	_close_btn.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	_close_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.65, 0.65))
	var sb_close := StyleBoxFlat.new()
	sb_close.bg_color = Color(0.18, 0.05, 0.07, 0.78)
	sb_close.border_color = Color(1.0, 0.35, 0.35, 0.35)
	sb_close.set_border_width_all(1)
	sb_close.set_corner_radius_all(4)
	_close_btn.add_theme_stylebox_override("normal", sb_close)
	var sb_close_hover := StyleBoxFlat.new()
	sb_close_hover.bg_color = Color(0.38, 0.08, 0.12, 0.92)
	sb_close_hover.border_color = Color(1.0, 0.45, 0.45, 0.85)
	sb_close_hover.set_border_width_all(1)
	sb_close_hover.set_corner_radius_all(4)
	_close_btn.add_theme_stylebox_override("hover", sb_close_hover)
	_close_btn.pressed.connect(_on_close_x_pressed)
	header_row.add_child(_close_btn)

	# --- Cuerpo horizontal: Mascota 3D arriba a la izquierda + Texto scrolleable a la derecha ---
	var body_row := HBoxContainer.new()
	body_row.add_theme_constant_override("separation", 10)
	body_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	main_vbox.add_child(body_row)

	var avatar_frame := PanelContainer.new()
	avatar_frame.custom_minimum_size = Vector2(92, 92)
	avatar_frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	avatar_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var av_style := StyleBoxFlat.new()
	av_style.bg_color = Color(0.015, 0.035, 0.08, 0.95)
	av_style.border_color = Color(0.0, 0.82, 0.95, 0.55)
	av_style.set_border_width_all(1)
	av_style.set_corner_radius_all(8)
	avatar_frame.add_theme_stylebox_override("panel", av_style)
	body_row.add_child(avatar_frame)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.custom_minimum_size = Vector2(88, 88)
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_frame.add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.name = "CompanionViewport"
	_viewport.size = Vector2i(176, 176)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_viewport)

	_setup_3d_stage()

	# Columna derecha: título del paso + texto con barra de scroll
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	text_col.add_theme_constant_override("separation", 4)
	body_row.add_child(text_col)

	_step_title_lbl = Label.new()
	_step_title_lbl.text = ""
	_step_title_lbl.clip_text = true
	_step_title_lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	_step_title_lbl.add_theme_font_size_override("font_size", 12)
	text_col.add_child(_step_title_lbl)

	_dialogue_lbl = RichTextLabel.new()
	_dialogue_lbl.bbcode_enabled = false
	_dialogue_lbl.fit_content = false
	_dialogue_lbl.scroll_active = true
	_dialogue_lbl.scroll_following = true
	_dialogue_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialogue_lbl.custom_minimum_size = Vector2(220, 72)
	_dialogue_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialogue_lbl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_dialogue_lbl.add_theme_color_override("default_color", Color(0.88, 0.93, 0.98))
	_dialogue_lbl.add_theme_font_size_override("normal_font_size", 11)
	_dialogue_lbl.gui_input.connect(_on_dialogue_gui_input)
	text_col.add_child(_dialogue_lbl)

	# --- Pie compacto: Objetivo + Saltar + Siguiente ---
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 6)
	main_vbox.add_child(footer_row)

	_objective_lbl = Label.new()
	_objective_lbl.text = ""
	_objective_lbl.visible = false
	_objective_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_objective_lbl.clip_text = true
	_objective_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	_objective_lbl.add_theme_font_size_override("font_size", 10)
	footer_row.add_child(_objective_lbl)

	var spacer_f := Control.new()
	spacer_f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer_f.name = "FooterSpacer"
	footer_row.add_child(spacer_f)

	_skip_btn = Button.new()
	_skip_btn.text = "⏳ Saltar (2s)"
	_skip_btn.disabled = true
	_skip_btn.custom_minimum_size = Vector2(88, 24)
	_skip_btn.add_theme_font_size_override("font_size", 10)
	_apply_tactical_btn_style(_skip_btn, Color(0.55, 0.65, 0.78, 0.7))
	_skip_btn.pressed.connect(_on_skip_pressed)
	footer_row.add_child(_skip_btn)

	_next_btn = Button.new()
	_next_btn.text = "Siguiente ▶"
	_next_btn.custom_minimum_size = Vector2(110, 24)
	_next_btn.add_theme_font_size_override("font_size", 10)
	_apply_tactical_btn_style(_next_btn, Color(0.0, 0.85, 1.0, 0.85))
	_next_btn.pressed.connect(_on_next_pressed)
	footer_row.add_child(_next_btn)


func _apply_tactical_btn_style(btn: Button, border_col: Color) -> void:
	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.03, 0.08, 0.14, 0.92)
	sb_n.border_color = border_col
	sb_n.set_border_width_all(1)
	sb_n.set_corner_radius_all(5)
	btn.add_theme_stylebox_override("normal", sb_n)

	var sb_h := StyleBoxFlat.new()
	sb_h.bg_color = Color(0.06, 0.16, 0.26, 0.98)
	sb_h.border_color = Color(0.2, 0.95, 1.0, 0.95)
	sb_h.set_border_width_all(1)
	sb_h.set_corner_radius_all(5)
	btn.add_theme_stylebox_override("hover", sb_h)

	var sb_d := StyleBoxFlat.new()
	sb_d.bg_color = Color(0.02, 0.04, 0.08, 0.7)
	sb_d.border_color = Color(0.3, 0.35, 0.45, 0.35)
	sb_d.set_border_width_all(1)
	sb_d.set_corner_radius_all(5)
	btn.add_theme_stylebox_override("disabled", sb_d)


func _setup_3d_stage() -> void:
	_camera_3d = Camera3D.new()
	_camera_3d.position = Vector3(0.0, 0.2, 2.75)
	_camera_3d.fov = 36.0
	_camera_3d.near = 0.05
	_camera_3d.far = 50.0
	_viewport.add_child(_camera_3d)
	_camera_3d.look_at(Vector3.ZERO, Vector3.UP)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
	key_light.light_energy = 1.65
	_viewport.add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(-1.6, 1.2, 1.6)
	rim_light.light_color = Color(0.25, 0.85, 1.0)
	rim_light.light_energy = 1.35
	rim_light.omni_range = 8.0
	_viewport.add_child(rim_light)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.85, 1.0)
	env.ambient_light_energy = 1.35
	env_node.environment = env
	_viewport.add_child(env_node)

	_model_holder = Node3D.new()
	_model_holder.name = "CompanionHolder"
	_viewport.add_child(_model_holder)


func _apply_companion_metadata(cfg: Dictionary) -> void:
	if is_instance_valid(_companion_name_lbl):
		_companion_name_lbl.text = str(cfg.get("companionName", "K.O.B.I."))
	if is_instance_valid(_companion_role_lbl):
		var title_txt := str(cfg.get("companionTitle", "Asistente Táctico Orbital")).strip_edges()
		_companion_role_lbl.text = ("· " + title_txt) if title_txt != "" else ""
	_base_model_scale = maxf(0.05, float(cfg.get("companionScale", 1.0)))
	_base_model_rot_y = deg_to_rad(float(cfg.get("companionRotY", 0.0)))
	_base_model_offset_y = float(cfg.get("companionOffsetY", 0.0))


func _load_companion_model(cfg: Dictionary) -> void:
	var glb_path: String = str(cfg.get("companionGlb", "")).strip_edges()
	if glb_path == _current_loaded_glb and _model_holder.get_child_count() > 0:
		return

	_current_loaded_glb = glb_path
	for child in _model_holder.get_children():
		child.queue_free()

	if glb_path != "" and ResourceLoader.exists(glb_path):
		var packed = load(glb_path)
		if packed is PackedScene:
			var inst = packed.instantiate()
			if is_instance_valid(inst) and inst is Node3D:
				_disable_animation_players(inst)
				_fit_model_to_stage(inst)
				_model_holder.add_child(inst)
				return

	# Placeholder 3D procedural si todavía no hay un .glb asignado
	_build_placeholder_drone()


func _disable_animation_players(node: Node) -> void:
	# Regla v421.0: evitar AnimationPlayer activo dentro de SubViewport
	if node is AnimationPlayer:
		var ap := node as AnimationPlayer
		ap.stop()
		ap.autoplay = ""
		ap.active = false
	for child in node.get_children():
		_disable_animation_players(child)


func _fit_model_to_stage(model_node: Node3D) -> void:
	var aabb := _compute_combined_aabb(model_node)
	var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	if max_dim > 0.001:
		var target_size := 1.45
		var norm_scale := target_size / max_dim
		model_node.scale = Vector3.ONE * norm_scale
		var center := aabb.position + (aabb.size * 0.5)
		model_node.position = -center * norm_scale
	_model_holder.scale = Vector3.ONE * _base_model_scale


func _compute_combined_aabb(node: Node) -> AABB:
	var combined := AABB()
	var has_bounds := false
	if node is VisualInstance3D:
		var vi := node as VisualInstance3D
		combined = vi.get_aabb()
		has_bounds = true
	for child in node.get_children():
		var child_box := _compute_combined_aabb(child)
		if child_box.size != Vector3.ZERO:
			if not has_bounds:
				combined = child_box
				has_bounds = true
			else:
				combined = combined.merge(child_box)
	return combined


func _build_placeholder_drone() -> void:
	var drone := Node3D.new()
	drone.name = "PlaceholderDrone"

	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.44
	sphere.height = 0.88
	core.mesh = sphere
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.08, 0.25, 0.42)
	core_mat.metallic = 0.6
	core_mat.roughness = 0.25
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.05, 0.78, 1.0)
	core_mat.emission_energy_multiplier = 0.65
	core.material_override = core_mat
	drone.add_child(core)

	var visor := MeshInstance3D.new()
	var visor_box := BoxMesh.new()
	visor_box.size = Vector3(0.42, 0.14, 0.16)
	visor.mesh = visor_box
	visor.position = Vector3(0.0, 0.06, 0.39)
	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.2, 0.95, 1.0)
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(0.1, 0.95, 1.0)
	visor_mat.emission_energy_multiplier = 2.0
	visor.material_override = visor_mat
	drone.add_child(visor)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.58
	torus.outer_radius = 0.66
	ring.mesh = torus
	ring.rotation_degrees = Vector3(68.0, 0.0, 18.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.05, 0.85, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.05, 0.85, 1.0)
	ring_mat.emission_energy_multiplier = 1.4
	ring.material_override = ring_mat
	drone.add_child(ring)

	_model_holder.add_child(drone)


func _layout_panel() -> void:
	if not is_instance_valid(_panel):
		return
	var vp_size := get_viewport().get_visible_rect().size
	var panel_w := clampf(vp_size.x * 0.31, 360.0, 430.0)
	_panel.custom_minimum_size = Vector2(panel_w, 0.0)
	_panel.size = Vector2(panel_w, 0.0)
	_panel.reset_size()
	var min_sz := _panel.get_combined_minimum_size()
	_panel.size = Vector2(panel_w, min_sz.y)
	_panel.position = Vector2(
		maxf(12.0, vp_size.x - panel_w - 16.0),
		16.0
	)


func _show_step(idx: int) -> void:
	if idx < 0 or idx >= _steps.size():
		_finish_tutorial()
		return

	_current_index = idx
	_step_elapsed = 0.0
	_step_completed_auto = false
	_auto_advance_timer = 0.0
	_move_tracking_ready = false

	var step: Dictionary = _steps[_current_index]
	_current_emotion = str(step.get("emotion", "neutral"))

	if is_instance_valid(_step_counter_lbl):
		_step_counter_lbl.text = "%d / %d" % [_current_index + 1, _steps.size()]
	if is_instance_valid(_step_title_lbl):
		_step_title_lbl.text = str(step.get("title", ""))

	_full_text = str(step.get("dialogue", ""))
	_visible_chars_float = 0.0
	_text_finished = _full_text.is_empty()
	if is_instance_valid(_dialogue_lbl):
		_dialogue_lbl.scroll_following = true
		_dialogue_lbl.text = _full_text
		_dialogue_lbl.visible_characters = 0 if not _text_finished else -1
		_dialogue_lbl.scroll_to_line(0)

	var trig: String = str(step.get("trigger", "manual_next"))
	var action_label: String = str(step.get("actionLabel", "")).strip_edges()
	var is_last := (_current_index >= _steps.size() - 1)
	var footer_spacer = _panel.find_child("FooterSpacer", true, false)

	if _is_interactive_trigger(trig):
		if is_instance_valid(_objective_lbl):
			_objective_lbl.visible = true
			_objective_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
			_objective_lbl.text = "🎯 " + (action_label if action_label != "" else _default_trigger_hint(trig))
		if is_instance_valid(footer_spacer):
			footer_spacer.visible = false
		if is_instance_valid(_next_btn):
			_next_btn.disabled = true
			_next_btn.text = "⏳ Esperando"
		_capture_move_origin()
	else:
		if is_instance_valid(_objective_lbl):
			_objective_lbl.visible = false
			_objective_lbl.text = ""
		if is_instance_valid(footer_spacer):
			footer_spacer.visible = true
		if is_instance_valid(_next_btn):
			_next_btn.disabled = false
			if is_last:
				_next_btn.text = action_label if action_label != "" else "Finalizar ✓"
			else:
				_next_btn.text = (action_label + " ▶") if action_label != "" else "Siguiente ▶"

	_update_hud_highlight(str(step.get("highlightHud", "")))
	call_deferred("_layout_panel")
	_send_tutorial_update("advance", _current_index)


func _is_interactive_trigger(trig: String) -> bool:
	return trig in ["player_move", "player_fire", "use_skill", "open_inventory", "open_quests", "open_map", "open_sector_map", "open_inspect", "open_clan", "open_party"]


func _default_trigger_hint(trig: String) -> String:
	match trig:
		"player_move": return "Mové tu nave (Click derecho en mapa o joystick)"
		"player_fire": return "Atacá o dispará (A / Q / W / E o barra)"
		"use_skill": return "Activá una esfera (E / R / D / F o barra)"
		"open_inventory": return "Abrí el Inventario / Hangar (tecla V)"
		"open_quests": return "Abrí Misiones (tecla L)"
		"open_map": return "Abrí el Mapa Galáctico (tecla M)"
		"open_sector_map": return "Abrí el Mapa del Sector (tecla TAB)"
		"open_inspect": return "Inspeccioná un objetivo (tecla Y)"
		"open_clan": return "Abrí el panel de Clan (tecla G)"
		"open_party": return "Abrí el panel de Escuadrón (tecla P)"
		_: return "Completá la acción"


func _capture_move_origin() -> void:
	var lp := _find_local_player()
	if is_instance_valid(lp):
		_move_start_pos = lp.global_position
		_move_tracking_ready = true


func _find_local_player() -> Node2D:
	var p_nodes := get_tree().get_nodes_in_group("player")
	if not p_nodes.is_empty() and p_nodes[0] is Node2D:
		return p_nodes[0] as Node2D
	var world = get_tree().get_first_node_in_group("world_node")
	if is_instance_valid(world) and "local_player" in world and is_instance_valid(world.local_player):
		return world.local_player as Node2D
	return null


func _update_hud_highlight(target_name: String) -> void:
	if not is_instance_valid(_highlight_rect):
		return
	var clean_name := target_name.strip_edges()
	if clean_name == "" or not is_instance_valid(_hud_ref):
		_highlight_rect.visible = false
		return

	var target_node = _hud_ref.get_node_or_null(clean_name)
	if not is_instance_valid(target_node) or not (target_node is Control) or not target_node.visible:
		_highlight_rect.visible = false
		return

	var ctrl := target_node as Control
	var rect := ctrl.get_global_rect()
	_highlight_rect.position = rect.position - Vector2(6.0, 6.0)
	_highlight_rect.size = rect.size + Vector2(12.0, 12.0)
	_highlight_rect.visible = true


func _process(delta: float) -> void:
	if not _is_active:
		return

	_elapsed_total += delta
	_step_elapsed += delta

	_update_skip_button()

	if not _text_finished and is_instance_valid(_dialogue_lbl):
		_visible_chars_float += TYPEWRITER_CHARS_PER_SEC * delta
		var chars_int := int(_visible_chars_float)
		if chars_int >= _full_text.length():
			_dialogue_lbl.visible_characters = -1
			_dialogue_lbl.scroll_following = false
			_text_finished = true
		else:
			_dialogue_lbl.visible_characters = chars_int

	_animate_companion(delta)
	_poll_interactive_triggers(delta)

	if is_instance_valid(_highlight_rect) and _highlight_rect.visible:
		_highlight_rect.modulate.a = 0.65 + 0.35 * sin(_elapsed_total * 5.0)


func _update_skip_button() -> void:
	if not is_instance_valid(_skip_btn):
		return
	if _elapsed_total >= _skip_delay:
		if _skip_btn.disabled:
			_skip_btn.disabled = false
			_skip_btn.text = "⏭ Saltar"
	else:
		var remaining := int(ceil(_skip_delay - _elapsed_total))
		_skip_btn.disabled = true
		_skip_btn.text = "⏳ Saltar (%ds)" % maxi(1, remaining)


func _animate_companion(delta: float) -> void:
	if not is_instance_valid(_model_holder):
		return

	var bob_amp := 0.06
	var bob_speed := 2.4
	var rot_speed := 0.55

	match _current_emotion:
		"happy", "celebrate":
			bob_amp = 0.10
			bob_speed = 4.0
			rot_speed = 1.1
		"alert":
			bob_amp = 0.04
			bob_speed = 6.5
			rot_speed = 0.25
		"explain":
			bob_amp = 0.05
			bob_speed = 2.8
			rot_speed = 0.7

	var talk_boost := 0.03 * absf(sin(_elapsed_total * 14.0)) if not _text_finished else 0.0
	_model_holder.position.y = _base_model_offset_y + sin(_elapsed_total * bob_speed) * bob_amp + talk_boost
	_model_holder.rotation.y = _base_model_rot_y + sin(_elapsed_total * rot_speed) * 0.42
	_model_holder.rotation.z = sin(_elapsed_total * 1.6) * 0.05

	var drone = _model_holder.get_node_or_null("PlaceholderDrone")
	if is_instance_valid(drone) and drone.get_child_count() >= 3:
		var ring = drone.get_child(2)
		if is_instance_valid(ring) and ring is Node3D:
			(ring as Node3D).rotate_y(delta * 1.4)


func _poll_interactive_triggers(delta: float) -> void:
	if _steps.is_empty() or _current_index >= _steps.size():
		return
	var step: Dictionary = _steps[_current_index]
	var trig: String = str(step.get("trigger", "manual_next"))

	if _step_completed_auto:
		_auto_advance_timer += delta
		if _auto_advance_timer >= 0.85:
			_advance_to_next_step()
		return

	if trig == "player_move" and _step_elapsed > 0.25:
		var lp := _find_local_player()
		if is_instance_valid(lp):
			if not _move_tracking_ready:
				_move_start_pos = lp.global_position
				_move_tracking_ready = true
			elif lp.global_position.distance_to(_move_start_pos) >= 40.0:
				_mark_step_objective_completed()


func _mark_step_objective_completed() -> void:
	_step_completed_auto = true
	_auto_advance_timer = 0.0
	if is_instance_valid(_objective_lbl):
		_objective_lbl.visible = true
		_objective_lbl.add_theme_color_override("font_color", Color(0.35, 0.95, 0.65))
		_objective_lbl.text = "✅ ¡Objetivo cumplido!"
	if is_instance_valid(_next_btn):
		_next_btn.disabled = false
		_next_btn.text = "Siguiente ▶"


func _on_network_player_fired(data: Dictionary) -> void:
	if not _is_active:
		return
	var nm = get_node_or_null("/root/NetworkManager")
	if not is_instance_valid(nm):
		return
	var shooter_id := str(data.get("id", data.get("playerId", "")))
	if shooter_id == "" or shooter_id == str(nm.my_socket_id):
		notify_tutorial_event("player_fire")


func _on_network_skill_used(data: Dictionary) -> void:
	if not _is_active:
		return
	var nm = get_node_or_null("/root/NetworkManager")
	if not is_instance_valid(nm):
		return
	var user_id := str(data.get("id", data.get("playerId", "")))
	if user_id == "" or user_id == str(nm.my_socket_id):
		notify_tutorial_event("use_skill")


func _on_dialogue_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _text_finished:
			_visible_chars_float = float(_full_text.length())
			_dialogue_lbl.visible_characters = -1
			_dialogue_lbl.scroll_following = false
			_text_finished = true


func _on_next_pressed() -> void:
	if not _is_active or _steps.is_empty() or _current_index >= _steps.size():
		return

	var step: Dictionary = _steps[_current_index]
	var trig: String = str(step.get("trigger", "manual_next"))
	if _is_interactive_trigger(trig) and not _step_completed_auto:
		return

	if not _text_finished and not _step_completed_auto:
		_visible_chars_float = float(_full_text.length())
		_dialogue_lbl.visible_characters = -1
		_dialogue_lbl.scroll_following = false
		_text_finished = true
		return

	_advance_to_next_step()


func _advance_to_next_step() -> void:
	if _current_index + 1 < _steps.size():
		_show_step(_current_index + 1)
	else:
		_finish_tutorial()


func _on_close_x_pressed() -> void:
	if not _is_active:
		return
	_send_tutorial_update("skip", _current_index)
	_close_tutorial()


func _on_skip_pressed() -> void:
	if not _is_active or _elapsed_total < _skip_delay:
		return
	_send_tutorial_update("skip", _current_index)
	_close_tutorial()


func _finish_tutorial() -> void:
	_send_tutorial_update("complete", _steps.size() - 1)
	_close_tutorial()


func _close_tutorial() -> void:
	_is_active = false
	visible = false
	if is_instance_valid(_highlight_rect):
		_highlight_rect.visible = false


func _send_tutorial_update(action: String, step_idx: int) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if is_instance_valid(nm) and nm.has_method("send_event"):
		nm.send_event("tutorialUpdate", {
			"action": action,
			"stepIndex": step_idx
		})
	if is_instance_valid(nm) and typeof(nm.current_user_data) == TYPE_DICTIONARY:
		var gd = nm.current_user_data.get("gameData", null)
		if typeof(gd) == TYPE_DICTIONARY:
			if not gd.has("tutorial") or typeof(gd["tutorial"]) != TYPE_DICTIONARY:
				gd["tutorial"] = {}
			gd["tutorial"]["lastStepIndex"] = step_idx
			if action == "complete" or action == "skip":
				gd["tutorial"]["completed"] = true
				gd["tutorial"]["skipped"] = (action == "skip")
			elif action == "reset":
				gd["tutorial"]["completed"] = false
				gd["tutorial"]["skipped"] = false

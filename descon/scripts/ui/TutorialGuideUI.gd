extends CanvasLayer
class_name TutorialGuideUI

# ==============================================================================
# TutorialGuideUI.gd - Guía de Juego con Mascota 3D y Checklist Multi-Objetivo
# - Mascota 3D alineada arriba a la izquierda, justo al lado del texto.
# - Resaltado automático en color ámbar/dorado para teclas y controles.
# - Soporte para {PLATFORM_SETTINGS_GUIDE} con detección automática PC / Android.
# - RichTextLabel con scroll siempre reseteado arriba al cambiar de paso.
# - Sistema de misiones/objetivos con check (1, 2 o N acciones requeridas).
# - Botón ✕ en cabecera (cierre inmediato) + botón Saltar desde el segundo 2.
# - Soporta AnimationPlayer en SubViewport (callback_mode_process = PHYSICS, regla v421.0)
#   y propulsores 3D anclados al hueso Hips de K.O.B.I.
# ==============================================================================

const ForgedUI = preload("res://scripts/ui/ForgedUIStyle.gd")
const StatColors = preload("res://scripts/ui/StatColors.gd")

const TYPEWRITER_CHARS_PER_SEC: float = 65.0
const SKIP_FALLBACK_SECONDS: float = 2.0
const KEY_COLOR_HEX: String = "#f2cf70"
const ACCENT_COLOR_HEX: String = "#d6b87a"

var _root: Control = null
var _panel: PanelContainer = null
var _highlight_rect: Panel = null

var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _model_holder: Node3D = null
var _camera_3d: Camera3D = null

var _companion_name_lbl: Label = null
var _companion_role_lbl: Label = null
var _prev_step_btn: Button = null
var _step_counter_lbl: Label = null
var _next_step_btn: Button = null
var _close_btn: Button = null
var _step_title_lbl: Label = null
var _dialogue_lbl: RichTextLabel = null
var _checklist_card: PanelContainer = null
var _checklist_scroll: ScrollContainer = null
var _checklist_box: VBoxContainer = null
var _skip_btn: Button = null
var _next_btn: Button = null

var _is_dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _has_custom_pos: bool = false
var _custom_pos: Vector2 = Vector2.ZERO

var _is_active: bool = false
var _steps: Array = []
var _current_index: int = 0
var _max_unlocked_index: int = 0
var _completed_steps: Dictionary = {}
var _elapsed_total: float = 0.0
var _step_elapsed: float = 0.0
var _skip_delay: float = SKIP_FALLBACK_SECONDS

var _full_plain_count: int = 0
var _visible_chars_float: float = 0.0
var _text_finished: bool = false

var _current_emotion: String = "neutral"
var _current_loaded_glb: String = ""
var _base_model_scale: float = 1.0
var _base_model_rot_y: float = 0.0
var _base_model_offset_y: float = 0.0
var _companion_anim_player: AnimationPlayer = null
var _companion_skeleton: Skeleton3D = null
var _thruster_particles: Array = []

var _move_start_pos: Vector2 = Vector2.ZERO
var _move_tracking_ready: bool = false
var _active_objectives: Array = []
var _all_objectives_done: bool = false
var _auto_advance_timer: float = 0.0
var _hud_ref: Node = null
var _key_multi_regex: RegEx = null
var _key_single_prefix_regex: RegEx = null
var _key_single_slash_regex: RegEx = null
var _mouse_regex: RegEx = null


func _ready() -> void:
	layer = 95
	visible = false
	_init_regexes()
	_build_ui()
	_connect_signals()


func _exit_tree() -> void:
	_disconnect_signals()


func _init_regexes() -> void:
	# Teclas multi-carácter (siempre seguras con límite de palabra Unicode/acentos)
	_key_multi_regex = RegEx.new()
	_key_multi_regex.compile("(?<![A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_#.])(TAB|ESC|ESPACIO|ENTER|F1|F2|F3|F4|ALT)(?![A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_]|\\.[A-Za-z0-9])")

	# Teclas de 1 carácter en MAYÚSCULA solo tras contexto de tecla o paréntesis/barra
	_key_single_prefix_regex = RegEx.new()
	_key_single_prefix_regex.compile("(?<=tecla |teclas |Usá |usá |Presioná |presioná |con |Con |slots |slot |\\(|/ )(A|Q|W|E|R|D|F|S|V|M|L|T|K|Y|P|G|Z|C|O|1)(?![A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_]|\\.[A-Za-z0-9])")

	# Tecla de 1 carácter al inicio de una lista con barras (ej: "Q / W / E" o "E / R / D / F")
	_key_single_slash_regex = RegEx.new()
	_key_single_slash_regex.compile("(?<![A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_#.\\[=])(A|Q|W|E|R|D|F|S|V|M|L|T|K|Y|P|G|Z|C|O|1)(?= /)")

	_mouse_regex = RegEx.new()
	_mouse_regex.compile("(?i)(?<![A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_])(click derecho|click izquierdo|clic derecho|clic izquierdo)(?![A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_])")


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

	_steps.clear()
	for st in raw_steps:
		if typeof(st) == TYPE_DICTIONARY and not bool(st.get("hidden", false)):
			_steps.append(st.duplicate(true))
	if _steps.is_empty():
		return
	_current_index = clampi(start_index, 0, _steps.size() - 1)
	if is_replay:
		_max_unlocked_index = 0
		_completed_steps.clear()
		_send_tutorial_update("reset", 0)
	else:
		_max_unlocked_index = maxi(_max_unlocked_index, _current_index)
	_elapsed_total = 0.0
	_skip_delay = maxf(0.0, float(cfg.get("skipDelaySeconds", SKIP_FALLBACK_SECONDS)))
	_is_active = true
	visible = true

	_apply_companion_metadata(cfg)
	_load_companion_model(cfg)
	_show_step(_current_index)
	call_deferred("_layout_panel")


func notify_tutorial_event(event_name: String) -> void:
	if not _is_active or _active_objectives.is_empty():
		return
	var changed := false
	for obj in _active_objectives:
		if not bool(obj.get("done", false)) and str(obj.get("trigger", "")) == event_name:
			obj["done"] = true
			_update_objective_row_visual(obj)
			changed = true
	if changed:
		_refresh_objectives_progress()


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

	# Marco resaltador de HUD en oro/bronce forjado (no bloquea clics del usuario)
	_highlight_rect = Panel.new()
	_highlight_rect.name = "HudHighlight"
	_highlight_rect.visible = false
	_highlight_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hl_style := StyleBoxFlat.new()
	hl_style.bg_color = ForgedUI.GOLD_GLOW
	hl_style.border_color = ForgedUI.GOLD_BRIGHT
	hl_style.set_border_width_all(3)
	hl_style.set_corner_radius_all(6)
	hl_style.shadow_color = Color(0.84, 0.72, 0.48, 0.35)
	hl_style.shadow_size = 8
	_highlight_rect.add_theme_stylebox_override("panel", hl_style)
	_root.add_child(_highlight_rect)

	# Panel compacto unificado al estilo forjado ("Aether & Gold": hierro pavonado + bronce envejecido)
	_panel = PanelContainer.new()
	_panel.name = "DialoguePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ForgedUI.apply_forged_chrome(_panel, true, false)
	_root.add_child(_panel)

	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_left", 12)
	outer_margin.add_theme_constant_override("margin_right", 12)
	outer_margin.add_theme_constant_override("margin_top", 10)
	outer_margin.add_theme_constant_override("margin_bottom", 12)
	_panel.add_child(outer_margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	main_vbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	outer_margin.add_child(main_vbox)

	# --- Cabecera forjada arrastrable con nombre, flechas ◀ ▶, paso y botón ✕ ---
	var header_bar := PanelContainer.new()
	header_bar.name = "HeaderBar"
	header_bar.custom_minimum_size = Vector2(0, 32)
	header_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	header_bar.tooltip_text = "Arrastrá para mover la guía"
	ForgedUI.bind_forged_header_feedback(header_bar)
	header_bar.gui_input.connect(_on_header_gui_input)
	main_vbox.add_child(header_bar)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 6)
	header_bar.add_child(header_row)

	_companion_name_lbl = Label.new()
	_companion_name_lbl.text = "K.O.B.I."
	_companion_name_lbl.theme_type_variation = &"ForgedTitle"
	_companion_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_companion_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_companion_name_lbl.add_theme_color_override("font_color", ForgedUI.TEXT_TITLE)
	_companion_name_lbl.add_theme_font_size_override("font_size", 14)
	header_row.add_child(_companion_name_lbl)

	_companion_role_lbl = Label.new()
	_companion_role_lbl.text = "· Asistente"
	_companion_role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_companion_role_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_companion_role_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_companion_role_lbl.clip_text = true
	_companion_role_lbl.add_theme_color_override("font_color", ForgedUI.TEXT_SECONDARY)
	_companion_role_lbl.add_theme_font_size_override("font_size", 12)
	header_row.add_child(_companion_role_lbl)

	_prev_step_btn = Button.new()
	_prev_step_btn.name = "PrevStepButton"
	_prev_step_btn.text = "◀"
	_prev_step_btn.tooltip_text = "Volver al paso anterior"
	_prev_step_btn.custom_minimum_size = Vector2(24, 22)
	_prev_step_btn.add_theme_font_size_override("font_size", 11)
	_apply_forged_btn_style(_prev_step_btn, "nav")
	_prev_step_btn.pressed.connect(_on_prev_arrow_pressed)
	header_row.add_child(_prev_step_btn)

	_step_counter_lbl = Label.new()
	_step_counter_lbl.text = "1 / 1"
	_step_counter_lbl.theme_type_variation = &"ForgedValue"
	_step_counter_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_step_counter_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_step_counter_lbl.add_theme_color_override("font_color", ForgedUI.GOLD_BRIGHT)
	_step_counter_lbl.add_theme_font_size_override("font_size", 12)
	header_row.add_child(_step_counter_lbl)

	_next_step_btn = Button.new()
	_next_step_btn.name = "NextStepButton"
	_next_step_btn.text = "▶"
	_next_step_btn.tooltip_text = "Adelantar al siguiente paso"
	_next_step_btn.custom_minimum_size = Vector2(24, 22)
	_next_step_btn.add_theme_font_size_override("font_size", 11)
	_apply_forged_btn_style(_next_step_btn, "nav")
	_next_step_btn.pressed.connect(_on_next_arrow_pressed)
	header_row.add_child(_next_step_btn)

	_close_btn = ForgedUI.make_close_button(_on_close_x_pressed, 24.0, "Cerrar guía (no volver a mostrar)")
	_close_btn.name = "CloseButton"
	header_row.add_child(_close_btn)

	# --- Cuerpo horizontal: Mascota 3D arriba a la izquierda + Texto scrolleable a la derecha ---
	var body_row := HBoxContainer.new()
	body_row.add_theme_constant_override("separation", 10)
	body_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	main_vbox.add_child(body_row)

	var avatar_frame := PanelContainer.new()
	avatar_frame.custom_minimum_size = Vector2(94, 94)
	avatar_frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	avatar_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var av_style := StyleBoxFlat.new()
	av_style.bg_color = ForgedUI.BG_INSET
	av_style.border_color = Color(ForgedUI.GOLD_PRIMARY.r, ForgedUI.GOLD_PRIMARY.g, ForgedUI.GOLD_PRIMARY.b, 0.72)
	av_style.border_width_left = 1
	av_style.border_width_right = 1
	av_style.border_width_top = 2
	av_style.border_width_bottom = 1
	av_style.set_corner_radius_all(4)
	av_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	av_style.shadow_size = 6
	av_style.shadow_offset = Vector2(0, 2)
	av_style.content_margin_left = 2
	av_style.content_margin_right = 2
	av_style.content_margin_top = 2
	av_style.content_margin_bottom = 2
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

	# Columna derecha: título del paso + texto BBCode con teclas resaltadas y scroll
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	text_col.add_theme_constant_override("separation", 4)
	body_row.add_child(text_col)

	_step_title_lbl = Label.new()
	_step_title_lbl.text = ""
	_step_title_lbl.theme_type_variation = &"ForgedSection"
	_step_title_lbl.clip_text = true
	_step_title_lbl.add_theme_color_override("font_color", ForgedUI.GOLD_BRIGHT)
	_step_title_lbl.add_theme_font_size_override("font_size", 14)
	text_col.add_child(_step_title_lbl)

	_dialogue_lbl = RichTextLabel.new()
	_dialogue_lbl.bbcode_enabled = true
	_dialogue_lbl.fit_content = false
	_dialogue_lbl.scroll_active = true
	_dialogue_lbl.scroll_following = false
	_dialogue_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialogue_lbl.custom_minimum_size = Vector2(220, 78)
	_dialogue_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialogue_lbl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_dialogue_lbl.add_theme_color_override("default_color", ForgedUI.TEXT_PRIMARY)
	_dialogue_lbl.add_theme_font_size_override("normal_font_size", 11)
	_dialogue_lbl.add_theme_font_size_override("bold_font_size", 11)
	_dialogue_lbl.gui_input.connect(_on_dialogue_gui_input)
	text_col.add_child(_dialogue_lbl)

	# --- Checklist de Misiones/Objetivos del Paso en tarjeta empotrada forjada ---
	_checklist_card = PanelContainer.new()
	_checklist_card.name = "ObjectivesCard"
	_checklist_card.visible = false
	var cl_style := ForgedUI.make_card_style(ForgedUI.GOLD_MUTED, ForgedUI.BG_INSET, 2)
	cl_style.content_margin_left = 8
	cl_style.content_margin_right = 8
	cl_style.content_margin_top = 5
	cl_style.content_margin_bottom = 5
	_checklist_card.add_theme_stylebox_override("panel", cl_style)
	main_vbox.add_child(_checklist_card)

	_checklist_scroll = ScrollContainer.new()
	_checklist_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_checklist_scroll.custom_minimum_size = Vector2(0, 24)
	_checklist_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_checklist_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_checklist_card.add_child(_checklist_scroll)

	_checklist_box = VBoxContainer.new()
	_checklist_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_checklist_box.add_theme_constant_override("separation", 3)
	_checklist_scroll.add_child(_checklist_box)

	# Separador sutil antes del pie
	var footer_sep := HSeparator.new()
	var sep_sb := StyleBoxLine.new()
	sep_sb.color = Color(ForgedUI.GOLD_MUTED.r, ForgedUI.GOLD_MUTED.g, ForgedUI.GOLD_MUTED.b, 0.45)
	sep_sb.thickness = 1
	footer_sep.add_theme_stylebox_override("separator", sep_sb)
	main_vbox.add_child(footer_sep)

	# --- Pie forjado: Saltar + Siguiente ---
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 8)
	footer_row.alignment = BoxContainer.ALIGNMENT_END
	main_vbox.add_child(footer_row)

	var spacer_f := Control.new()
	spacer_f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_row.add_child(spacer_f)

	_skip_btn = Button.new()
	_skip_btn.text = "SALTAR (2s)"
	_skip_btn.disabled = true
	_skip_btn.custom_minimum_size = Vector2(96, 26)
	_skip_btn.add_theme_font_size_override("font_size", 12)
	_apply_forged_btn_style(_skip_btn, "secondary")
	_skip_btn.pressed.connect(_on_skip_pressed)
	footer_row.add_child(_skip_btn)

	_next_btn = Button.new()
	_next_btn.text = "SIGUIENTE ▶"
	_next_btn.custom_minimum_size = Vector2(128, 26)
	_next_btn.add_theme_font_size_override("font_size", 12)
	_apply_forged_btn_style(_next_btn, "primary")
	_next_btn.pressed.connect(_on_next_pressed)
	footer_row.add_child(_next_btn)


func _apply_forged_btn_style(btn: Button, variant: String = "secondary") -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var sb_n := StyleBoxFlat.new()
	sb_n.border_width_left = 1
	sb_n.border_width_right = 1
	sb_n.border_width_top = 1
	sb_n.border_width_bottom = 2
	sb_n.set_corner_radius_all(3)
	sb_n.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb_n.shadow_size = 4
	sb_n.shadow_offset = Vector2(0, 1)

	match variant:
		"nav":
			sb_n.bg_color = Color(0.088, 0.080, 0.070, 0.96)
			sb_n.border_color = Color(0.52, 0.42, 0.27, 0.88)
			sb_n.content_margin_left = 4
			sb_n.content_margin_right = 4
			sb_n.content_margin_top = 1
			sb_n.content_margin_bottom = 1
		"primary":
			sb_n.bg_color = Color(0.135, 0.110, 0.076, 0.98)
			sb_n.border_color = Color(0.76, 0.63, 0.40, 0.94)
			sb_n.content_margin_left = 10
			sb_n.content_margin_right = 10
			sb_n.content_margin_top = 3
			sb_n.content_margin_bottom = 3
		_:
			sb_n.bg_color = Color(0.082, 0.075, 0.066, 0.95)
			sb_n.border_color = Color(0.42, 0.34, 0.22, 0.82)
			sb_n.content_margin_left = 10
			sb_n.content_margin_right = 10
			sb_n.content_margin_top = 3
			sb_n.content_margin_bottom = 3

	var sb_h := sb_n.duplicate()
	if variant == "primary":
		sb_h.bg_color = Color(0.195, 0.160, 0.108, 0.99)
		sb_h.border_color = Color(0.95, 0.83, 0.56, 0.98)
	else:
		sb_h.bg_color = Color(0.145, 0.125, 0.098, 0.98)
		sb_h.border_color = ForgedUI.GOLD_BRIGHT
	sb_h.shadow_color = Color(0.75, 0.58, 0.30, 0.25)
	sb_h.shadow_size = 6

	var sb_p := sb_n.duplicate()
	sb_p.bg_color = Color(0.055, 0.048, 0.040, 0.99)
	sb_p.border_color = ForgedUI.GOLD_BRIGHT
	sb_p.border_width_top = 2
	sb_p.border_width_bottom = 1

	var sb_d := sb_n.duplicate()
	sb_d.bg_color = Color(0.048, 0.045, 0.042, 0.72)
	sb_d.border_color = Color(0.24, 0.21, 0.18, 0.55)
	sb_d.shadow_size = 0

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("disabled", sb_d)
	btn.add_theme_stylebox_override("focus", sb_h)

	if variant == "primary":
		btn.add_theme_color_override("font_color", Color(0.97, 0.90, 0.74, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.85, 1.0))
		btn.add_theme_color_override("font_pressed_color", ForgedUI.GOLD_BRIGHT)
	elif variant == "nav":
		btn.add_theme_color_override("font_color", ForgedUI.TEXT_TITLE)
		btn.add_theme_color_override("font_hover_color", Color(0.99, 0.94, 0.82, 1.0))
		btn.add_theme_color_override("font_pressed_color", ForgedUI.GOLD_BRIGHT)
	else:
		btn.add_theme_color_override("font_color", ForgedUI.TEXT_SECONDARY)
		btn.add_theme_color_override("font_hover_color", ForgedUI.TEXT_TITLE)
		btn.add_theme_color_override("font_pressed_color", ForgedUI.GOLD_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", ForgedUI.TEXT_MUTED)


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
	_companion_anim_player = null
	_companion_skeleton = null
	_thruster_particles.clear()
	for child in _model_holder.get_children():
		child.queue_free()

	if glb_path != "" and ResourceLoader.exists(glb_path):
		var packed = load(glb_path)
		if packed is PackedScene:
			var inst = packed.instantiate()
			if is_instance_valid(inst) and inst is Node3D:
				_fit_model_to_stage(inst)
				_model_holder.add_child(inst)
				_setup_companion_animations(inst)
				_setup_companion_thrusters(inst)
				_play_companion_anim_for_emotion(_current_emotion)
				return

	_build_placeholder_drone()


func _find_animation_player_deep(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player_deep(child)
		if is_instance_valid(found):
			return found
	return null


func _find_skeleton_deep(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton_deep(child)
		if is_instance_valid(found):
			return found
	return null


func _setup_companion_animations(model_node: Node) -> void:
	var ap := _find_animation_player_deep(model_node)
	if not is_instance_valid(ap):
		return

	# CRÍTICO: PHYSICS evita freeze en SubViewport (bug Godot 4.6/4.7)
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	ap.active = true
	ap.autoplay = ""

	# Configurar loop en animaciones cíclicas
	for anim_name in ap.get_animation_list():
		var anim := ap.get_animation(anim_name)
		if not is_instance_valid(anim):
			continue
		var lower := anim_name.to_lower()
		if lower in ["idle", "hablar", "reparar"]:
			anim.loop_mode = Animation.LOOP_LINEAR
		elif lower == "saludo":
			anim.loop_mode = Animation.LOOP_NONE

	if not ap.animation_finished.is_connected(_on_companion_anim_finished):
		ap.animation_finished.connect(_on_companion_anim_finished)

	_companion_anim_player = ap


func _on_companion_anim_finished(anim_name: StringName) -> void:
	if not is_instance_valid(_companion_anim_player):
		return
	if String(anim_name).to_lower() == "saludo":
		_play_anim_safe("Idle", 0.25)


func _play_anim_safe(target_name: String, blend: float = 0.2) -> void:
	if not is_instance_valid(_companion_anim_player):
		return
	var anim_list := _companion_anim_player.get_animation_list()
	var resolved := ""
	if anim_list.has(target_name):
		resolved = target_name
	else:
		var lower_target := target_name.to_lower()
		for a in anim_list:
			if a.to_lower() == lower_target:
				resolved = a
				break
	if resolved == "":
		if anim_list.has("Idle"):
			resolved = "Idle"
		elif not anim_list.is_empty():
			resolved = anim_list[0]
	if resolved != "" and _companion_anim_player.current_animation != resolved:
		_companion_anim_player.play(resolved, blend)


func _play_companion_anim_for_emotion(emotion: String) -> void:
	if not is_instance_valid(_companion_anim_player):
		return
	match emotion:
		"happy", "celebrate":
			# Forzar reinicio de Saludo al entrar a un paso alegre
			if _companion_anim_player.has_animation("Saludo"):
				_companion_anim_player.stop()
				_companion_anim_player.play("Saludo", 0.15)
			else:
				_play_anim_safe("Idle", 0.2)
		"explain":
			if not _text_finished:
				_play_anim_safe("Hablar", 0.2)
			else:
				_play_anim_safe("Idle", 0.25)
		"alert":
			_play_anim_safe("Reparar", 0.2)
		_:
			_play_anim_safe("Idle", 0.25)


func _setup_companion_thrusters(model_node: Node) -> void:
	var skel := _find_skeleton_deep(model_node)
	if not is_instance_valid(skel):
		return
	var hips_idx := skel.find_bone("Hips")
	if hips_idx < 0:
		return

	_companion_skeleton = skel

	# BoneAttachment3D enganchado a Hips para que las llamas acompañen todas las animaciones
	var attach := BoneAttachment3D.new()
	attach.name = "HipsThrusterAttachment"
	attach.bone_name = "Hips"
	attach.bone_idx = hips_idx
	skel.add_child(attach)

	# Rampa de color azul-cian brillante compatible con SubViewport transparente
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.65, 1.0])
	grad.colors = PackedColorArray([
		Color(0.85, 0.98, 1.0, 0.95),
		Color(0.2, 0.85, 1.0, 0.8),
		Color(0.05, 0.42, 0.95, 0.35),
		Color(0.02, 0.18, 0.6, 0.0)
	])
	var color_tex := GradientTexture1D.new()
	color_tex.gradient = grad

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.75))
	scale_curve.add_point(Vector2(0.25, 0.9))
	scale_curve.add_point(Vector2(1.0, 0.0))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve

	var proc_mat := ParticleProcessMaterial.new()
	proc_mat.direction = Vector3(0.0, -1.0, 0.0)
	proc_mat.spread = 8.0
	proc_mat.initial_velocity_min = 1.4
	proc_mat.initial_velocity_max = 2.1
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 2.2
	proc_mat.damping_max = 3.2
	proc_mat.scale_curve = scale_tex
	proc_mat.color_ramp = color_tex

	# Textura radial suave para cada partícula
	var radial_grad := Gradient.new()
	radial_grad.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	radial_grad.colors = PackedColorArray([
		Color(1, 1, 1, 1),
		Color(1, 1, 1, 0.65),
		Color(1, 1, 1, 0.18),
		Color(1, 1, 1, 0)
	])
	var radial_tex := GradientTexture2D.new()
	radial_tex.gradient = radial_grad
	radial_tex.fill = GradientTexture2D.FILL_RADIAL
	radial_tex.fill_from = Vector2(0.5, 0.5)

	var mesh_mat := StandardMaterial3D.new()
	mesh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mesh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh_mat.vertex_color_use_as_albedo = true
	mesh_mat.albedo_texture = radial_tex
	mesh_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mesh_mat.billboard_keep_scale = true

	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	quad.material = mesh_mat

	# Coordenadas exactas de los 2 propulsores inferiores respecto a Hips (medidas en Blender)
	var thruster_offsets := {
		"ThrusterParticles_R": Vector3(-0.145, -0.105, -0.037),
		"ThrusterParticles_L": Vector3(0.148, -0.105, 0.015),
	}

	for t_name in thruster_offsets:
		var gp := GPUParticles3D.new()
		gp.name = t_name
		gp.amount = 36
		gp.lifetime = 0.16
		gp.preprocess = 0.16
		gp.local_coords = true
		gp.visibility_aabb = AABB(Vector3(-0.6, -0.8, -0.6), Vector3(1.2, 1.2, 1.2))
		gp.process_material = proc_mat
		gp.draw_pass_1 = quad
		gp.position = thruster_offsets[t_name]
		gp.emitting = true
		attach.add_child(gp)
		_thruster_particles.append(gp)


func _fit_model_to_stage(model_node: Node3D) -> void:
	var aabb := _compute_combined_aabb(model_node)
	var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	if max_dim > 0.001:
		var target_size := 1.40
		var norm_scale := target_size / max_dim
		model_node.scale = Vector3.ONE * norm_scale
		var center := aabb.position + (aabb.size * 0.5)
		# Subir un pelín para dar aire abajo a las llamas de los 2 propulsores
		model_node.position = (-center * norm_scale) + Vector3(0.0, 0.05, 0.0)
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
	var panel_w := clampf(vp_size.x * 0.32, 370.0, 445.0)
	_panel.custom_minimum_size = Vector2(panel_w, 0.0)
	_panel.size = Vector2(panel_w, 0.0)
	_panel.reset_size()
	var min_sz := _panel.get_combined_minimum_size()
	_panel.size = Vector2(panel_w, min_sz.y)
	if _has_custom_pos:
		_custom_pos.x = clampf(_custom_pos.x, 0.0, maxf(0.0, vp_size.x - _panel.size.x))
		_custom_pos.y = clampf(_custom_pos.y, 0.0, maxf(0.0, vp_size.y - _panel.size.y))
		_panel.position = _custom_pos
	else:
		_panel.position = Vector2(
			maxf(12.0, vp_size.x - panel_w - 16.0),
			16.0
		)


func _on_header_gui_input(event: InputEvent) -> void:
	if not is_instance_valid(_panel):
		return
	var handled := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_is_dragging = true
			_drag_offset = _panel.global_position - event.global_position
		else:
			_is_dragging = false
		handled = true
	elif event is InputEventScreenTouch:
		if event.pressed:
			_is_dragging = true
			_drag_offset = _panel.global_position - event.position
		else:
			_is_dragging = false
		handled = true
	elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and _is_dragging:
		var ev_pos: Vector2 = event.global_position if "global_position" in event else event.position
		var new_pos := ev_pos + _drag_offset
		var vp_size := get_viewport().get_visible_rect().size
		new_pos.x = clampf(new_pos.x, 0.0, maxf(0.0, vp_size.x - _panel.size.x))
		new_pos.y = clampf(new_pos.y, 0.0, maxf(0.0, vp_size.y - _panel.size.y))
		_panel.position = new_pos
		_has_custom_pos = true
		_custom_pos = new_pos
		handled = true

	if handled:
		get_viewport().set_input_as_handled()


func _reset_dialogue_scroll() -> void:
	if is_instance_valid(_dialogue_lbl):
		_dialogue_lbl.scroll_to_line(0)
		var vbar: VScrollBar = _dialogue_lbl.get_v_scroll_bar()
		if is_instance_valid(vbar):
			vbar.value = 0.0
	if is_instance_valid(_checklist_scroll):
		_checklist_scroll.scroll_vertical = 0


func _is_android_or_mobile_mode() -> bool:
	if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
		return true
	var sm = get_node_or_null("/root/SettingsManager")
	if is_instance_valid(sm):
		if bool(sm.get("mobile_mode")):
			return true
		if sm.has_method("is_mobile_platform") and bool(sm.is_mobile_platform()):
			return true
	return false


func _get_platform_settings_recommendation() -> String:
	if _is_android_or_mobile_mode():
		return "\n\n📱 RECOMENDACIÓN DETECTADA (ANDROID / MÓVIL):\n" + \
			"• Celular gama baja: Calidad Gráfica Baja, Escala 3D 0.50–0.60, límite 30 FPS y desactivá Efectos del Cielo y Esferas Orbitales.\n" + \
			"• Celular gama media: Calidad Media, Escala 3D 0.75, límite 60 FPS.\n" + \
			"• Celular gama alta: Calidad Alta, Escala 3D 0.90–1.0 y 60–90 FPS.\n" + \
			"• Ajustá Sensibilidad de Apuntado y Cámara Táctil en Configuraciones para mayor comodidad."
	return "\n\n💻 RECOMENDACIÓN DETECTADA (PC):\n" + \
		"• PC básica / GPU integrada: Calidad Gráfica Baja, Escala 3D 0.65–0.75, 60 FPS, resolución 1280x720 y desactivá Efectos Avanzados del Cielo.\n" + \
		"• PC gama media (GTX 1050 / RX 560 o equivalente): Calidad Media, Escala 3D 0.85–1.0 y 60–90 FPS.\n" + \
		"• PC gamer dedicada (RTX / RX moderna): Calidad Alta, Escala 3D 1.0, 120 FPS y todos los efectos activos."


func _format_dialogue_bbcode(raw_text: String) -> String:
	var txt := raw_text.replace("{PLATFORM_SETTINGS_GUIDE}", _get_platform_settings_recommendation())
	txt = txt.replace("[", "[lb]")
	var tag_open := "[color=" + KEY_COLOR_HEX + "][b]"
	var tag_close := "[/b][/color]"
	if is_instance_valid(_mouse_regex):
		txt = _mouse_regex.sub(txt, tag_open + "$1" + tag_close, true)
	if is_instance_valid(_key_multi_regex):
		txt = _key_multi_regex.sub(txt, tag_open + "$1" + tag_close, true)
	if is_instance_valid(_key_single_prefix_regex):
		txt = _key_single_prefix_regex.sub(txt, tag_open + "$1" + tag_close, true)
	if is_instance_valid(_key_single_slash_regex):
		txt = _key_single_slash_regex.sub(txt, tag_open + "$1" + tag_close, true)
	txt = txt.replace("📱 RECOMENDACIÓN DETECTADA (ANDROID / MÓVIL):", "[color=" + ACCENT_COLOR_HEX + "][b]📱 RECOMENDACIÓN DETECTADA (ANDROID / MÓVIL):[/b][/color]")
	txt = txt.replace("💻 RECOMENDACIÓN DETECTADA (PC):", "[color=" + ACCENT_COLOR_HEX + "][b]💻 RECOMENDACIÓN DETECTADA (PC):[/b][/color]")
	return txt


func _show_step(idx: int) -> void:
	if idx < 0 or idx >= _steps.size():
		_finish_tutorial()
		return

	_current_index = idx
	_max_unlocked_index = maxi(_max_unlocked_index, _current_index)
	_step_elapsed = 0.0
	_all_objectives_done = false
	_auto_advance_timer = 0.0
	_move_tracking_ready = false

	var step: Dictionary = _steps[_current_index]
	_current_emotion = str(step.get("emotion", "neutral"))

	if is_instance_valid(_step_counter_lbl):
		_step_counter_lbl.text = "%d / %d" % [_current_index + 1, _steps.size()]
	if is_instance_valid(_step_title_lbl):
		_step_title_lbl.text = str(step.get("title", ""))

	var raw_dialogue: String = str(step.get("dialogue", ""))
	var bbcode_dialogue: String = _format_dialogue_bbcode(raw_dialogue)
	_visible_chars_float = 0.0
	if is_instance_valid(_dialogue_lbl):
		_dialogue_lbl.scroll_following = false
		_dialogue_lbl.text = bbcode_dialogue
		_full_plain_count = _dialogue_lbl.get_total_character_count()
		_text_finished = (_full_plain_count <= 0)
		_dialogue_lbl.visible_characters = 0 if not _text_finished else -1

	_build_step_objectives(step)
	_update_nav_arrows()
	_reset_dialogue_scroll()
	call_deferred("_reset_dialogue_scroll")

	_update_hud_highlight(str(step.get("highlightHud", "")))
	_play_companion_anim_for_emotion(_current_emotion)
	call_deferred("_layout_panel")
	_send_tutorial_update("advance", _current_index)


func _update_nav_arrows() -> void:
	if is_instance_valid(_prev_step_btn):
		_prev_step_btn.disabled = (_current_index <= 0)
	if is_instance_valid(_next_step_btn):
		var has_next := (_current_index + 1 < _steps.size())
		var can_forward := _all_objectives_done or (_current_index < _max_unlocked_index) or bool(_completed_steps.get(_current_index, false))
		_next_step_btn.disabled = (not has_next) or (not can_forward)


func _on_prev_arrow_pressed() -> void:
	if not _is_active or _current_index <= 0:
		return
	_show_step(_current_index - 1)


func _on_next_arrow_pressed() -> void:
	if not _is_active or _current_index + 1 >= _steps.size():
		return
	var can_forward := _all_objectives_done or (_current_index < _max_unlocked_index) or bool(_completed_steps.get(_current_index, false))
	if not can_forward:
		return
	_show_step(_current_index + 1)


func _build_step_objectives(step: Dictionary) -> void:
	_active_objectives.clear()
	if is_instance_valid(_checklist_box):
		for ch in _checklist_box.get_children():
			ch.queue_free()

	var raw_objs = step.get("objectives", [])
	if typeof(raw_objs) == TYPE_ARRAY and not raw_objs.is_empty():
		for item in raw_objs:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var o_trig: String = str(item.get("trigger", "")).strip_edges()
			if o_trig == "":
				continue
			var o_lbl: String = str(item.get("label", "")).strip_edges()
			if o_lbl == "":
				o_lbl = _default_trigger_hint(o_trig)
			_active_objectives.append({
				"trigger": o_trig,
				"label": o_lbl,
				"done": false,
				"row_label": null
			})
	else:
		var trig: String = str(step.get("trigger", "manual_next")).strip_edges()
		if _is_interactive_trigger(trig):
			var action_label: String = str(step.get("actionLabel", "")).strip_edges()
			if action_label == "":
				action_label = _default_trigger_hint(trig)
			_active_objectives.append({
				"trigger": trig,
				"label": action_label,
				"done": false,
				"row_label": null
			})

	if _active_objectives.is_empty():
		_completed_steps[_current_index] = true
		if is_instance_valid(_checklist_card):
			_checklist_card.visible = false
		_all_objectives_done = true
		var is_last := (_current_index >= _steps.size() - 1)
		var btn_label: String = str(step.get("actionLabel", "")).strip_edges().to_upper()
		if is_instance_valid(_next_btn):
			_next_btn.disabled = false
			if is_last:
				_next_btn.text = btn_label if btn_label != "" else "FINALIZAR ✓"
			else:
				_next_btn.text = (btn_label + " ▶") if btn_label != "" else "SIGUIENTE ▶"
		return

	var already_completed := bool(_completed_steps.get(_current_index, false)) or (_current_index < _max_unlocked_index)
	if is_instance_valid(_checklist_scroll) and is_instance_valid(_checklist_box):
		for obj in _active_objectives:
			if already_completed:
				obj["done"] = true
			var row_lbl := RichTextLabel.new()
			row_lbl.bbcode_enabled = true
			row_lbl.fit_content = true
			row_lbl.scroll_active = false
			row_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_lbl.add_theme_font_size_override("normal_font_size", 10)
			row_lbl.add_theme_font_size_override("bold_font_size", 10)
			obj["row_label"] = row_lbl
			_update_objective_row_visual(obj)
			_checklist_box.add_child(row_lbl)
			if not already_completed and str(obj.get("trigger", "")) == "player_move":
				_capture_move_origin()

		var rows_count := _active_objectives.size()
		var box_h := clampf(float(rows_count) * 19.0 + 4.0, 22.0, 68.0)
		_checklist_scroll.custom_minimum_size = Vector2(0.0, box_h)
		if is_instance_valid(_checklist_card):
			_checklist_card.visible = true

	_refresh_objectives_progress()


func _update_objective_row_visual(obj: Dictionary) -> void:
	var row_lbl = obj.get("row_label", null)
	if not is_instance_valid(row_lbl):
		return
	var lbl := row_lbl as RichTextLabel
	var txt: String = _format_dialogue_bbcode(str(obj.get("label", "")))
	if bool(obj.get("done", false)):
		lbl.text = "[color=" + StatColors.hex(StatColors.POSITIVE) + "][b]✓[/b] " + str(obj.get("label", "")).replace("[", "[lb]") + "[/color]"
	else:
		lbl.text = "[color=#e8e3d9][color=#c9a86a]◆[/color] " + txt + "[/color]"


func _refresh_objectives_progress() -> void:
	var total := _active_objectives.size()
	if total == 0:
		_all_objectives_done = true
		return
	var done_count := 0
	for obj in _active_objectives:
		if bool(obj.get("done", false)):
			done_count += 1

	_all_objectives_done = (done_count >= total)
	if _all_objectives_done:
		_completed_steps[_current_index] = true
	if is_instance_valid(_next_btn):
		if _all_objectives_done:
			_next_btn.disabled = false
			var is_last := (_current_index >= _steps.size() - 1)
			_next_btn.text = "FINALIZAR ✓" if is_last else "SIGUIENTE ▶"
		else:
			_next_btn.disabled = true
			_next_btn.text = "PROGRESO (%d/%d)" % [done_count, total]
	_update_nav_arrows()


func _is_interactive_trigger(trig: String) -> bool:
	return trig in ["player_move", "player_stop", "select_target", "player_fire", "use_skill", "open_inventory", "open_logistics", "open_quests", "open_map", "open_sector_map", "open_inspect", "open_clan", "open_party", "open_talents", "open_combos", "open_stats"]


func _default_trigger_hint(trig: String) -> String:
	match trig:
		"player_move": return "Mové tu nave (Click derecho en mapa o joystick)"
		"player_stop": return "Frená en seco con la tecla S"
		"select_target": return "Fijá un objetivo con Click izquierdo"
		"player_fire": return "Atacá o dispará (A / Q / W / E o barra)"
		"use_skill": return "Activá una esfera (E / R / D / F o barra)"
		"open_inventory": return "Abrí tu Equipamiento (tecla V)"
		"open_logistics": return "Abrí Logística / Tienda / Crafteo (tecla F1)"
		"open_quests": return "Abrí Misiones (tecla L)"
		"open_map": return "Abrí Navegación Galáctica (tecla M)"
		"open_sector_map": return "Abrí el Mapa del Sector (tecla TAB)"
		"open_inspect": return "Inspeccioná un objetivo (tecla Y)"
		"open_clan": return "Abrí el panel de Clan (tecla G)"
		"open_party": return "Abrí el panel de Escuadrón (tecla P)"
		"open_talents": return "Abrí el Árbol de Talentos (tecla T)"
		"open_combos": return "Abrí Combos y Sinergias (tecla K)"
		"open_stats": return "Abrí Estadísticas del Piloto (tecla C)"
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
		if chars_int >= _full_plain_count:
			_dialogue_lbl.visible_characters = -1
			_text_finished = true
			if _current_emotion == "explain":
				_play_anim_safe("Idle", 0.3)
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
			_skip_btn.text = "SALTAR"
	else:
		var remaining := int(ceil(_skip_delay - _elapsed_total))
		_skip_btn.disabled = true
		_skip_btn.text = "SALTAR (%ds)" % maxi(1, remaining)


func _animate_companion(delta: float) -> void:
	if not is_instance_valid(_model_holder):
		return

	if is_instance_valid(_companion_anim_player):
		# Cuando el esqueleto 3D reproduce sus animaciones, el Holder solo hace un giro sutil hacia cámara
		var gentle_rot := 0.14
		if _current_emotion == "alert":
			gentle_rot = 0.08
		_model_holder.position.y = _base_model_offset_y
		_model_holder.rotation.y = _base_model_rot_y + sin(_elapsed_total * 0.65) * gentle_rot
		_model_holder.rotation.z = 0.0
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
	if _active_objectives.is_empty():
		return

	if _all_objectives_done:
		# Solo auto-avanzar si el usuario completó el paso recién ahora (no al revisitar un paso ya hecho)
		if _step_elapsed > 0.1 and _current_index >= _max_unlocked_index and not bool(_completed_steps.get("auto_" + str(_current_index), false)):
			_auto_advance_timer += delta
			if _auto_advance_timer >= 0.9:
				_completed_steps["auto_" + str(_current_index)] = true
				_advance_to_next_step()
		return

	if _step_elapsed <= 0.15:
		return

	var any_changed := false
	for obj in _active_objectives:
		if bool(obj.get("done", false)):
			continue
		var trig: String = str(obj.get("trigger", ""))
		var met := false
		match trig:
			"player_move":
				var lp := _find_local_player()
				if is_instance_valid(lp):
					if not _move_tracking_ready:
						_move_start_pos = lp.global_position
						_move_tracking_ready = true
					elif lp.global_position.distance_to(_move_start_pos) >= 40.0:
						met = true
			"player_stop":
				if InputMap.has_action("stay_still") and Input.is_action_just_pressed("stay_still"):
					met = true
				elif Input.is_key_pressed(KEY_S) and _step_elapsed > 0.25:
					met = true
			"select_target":
				if is_instance_valid(_hud_ref) and "_target_entity" in _hud_ref and is_instance_valid(_hud_ref._target_entity):
					met = true
			_:
				if _is_window_trigger_satisfied(trig):
					met = true

		if met:
			obj["done"] = true
			_update_objective_row_visual(obj)
			any_changed = true

	if any_changed:
		_refresh_objectives_progress()


func _is_window_trigger_satisfied(trig: String) -> bool:
	match trig:
		"open_map":
			return _is_group_open("player_map_ui")
		"open_inventory":
			return _is_group_open("player_inventory_ui")
		"open_logistics":
			return _is_group_open("main_inventory_ui")
		"open_quests":
			return _is_group_open("player_quests_ui")
		"open_clan":
			return _is_group_open("player_clan_ui")
		"open_party":
			return _is_group_open("player_party_ui")
		"open_inspect":
			return _is_group_open("player_inspect_ui")
		"open_talents":
			return _is_group_open("player_talents_ui")
		"open_combos":
			return _is_group_open("player_combos_ui")
		"open_stats":
			return _is_group_open("player_stats_ui")
		"open_sector_map":
			var hud = get_node_or_null("/root/MainGame/HUD/MainHUD")
			if is_instance_valid(_hud_ref):
				hud = _hud_ref
			if is_instance_valid(hud):
				var mm = hud.find_child("Minimap", true, false)
				if is_instance_valid(mm) and "world_map_dialog" in mm and is_instance_valid(mm.world_map_dialog):
					return bool(mm.world_map_dialog.visible)
			return false
		_:
			return false


func _is_group_open(group_name: String) -> bool:
	for node in get_tree().get_nodes_in_group(group_name):
		if not is_instance_valid(node):
			continue
		if "is_open" in node and bool(node.get("is_open")):
			return true
		if node is CanvasItem and (node as CanvasItem).visible:
			return true
	return false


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
			_visible_chars_float = float(_full_plain_count)
			_dialogue_lbl.visible_characters = -1
			_text_finished = true
			if _current_emotion == "explain":
				_play_anim_safe("Idle", 0.3)


func _on_next_pressed() -> void:
	if not _is_active or _steps.is_empty() or _current_index >= _steps.size():
		return

	if not _all_objectives_done:
		return

	if not _text_finished and _active_objectives.is_empty():
		_visible_chars_float = float(_full_plain_count)
		_dialogue_lbl.visible_characters = -1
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

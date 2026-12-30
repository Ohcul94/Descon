extends RefCounted

# ==============================================================================
# ForgedUIStyle.gd - Sistema de Diseño AAA "Aether & Gold" (Descon UI v1.0)
# ==============================================================================
# Diseñado para unificar toda la UI del juego al estilo de los iconos de
# Talentos y Habilidades:
#   - Metal obsidiana / acero forjado cepillado
#   - Marcos y jerarquía en oro envejecido / latón mecanizado
#   - Acentos cian/esmeralda/naranja estrictamente semánticos (StatColors)
#   - Cero emojis del sistema; iconografía propia + geometría sub-píxel
#   - Compatible con SettingsManager (font_size_menus, bold_menus) y escalado
# ==============================================================================

# --- PALETA ESTRUCTURAL (Obsidiana cálida / hierro pavonado / bronce envejecido) ---
const BG_VOID         := Color(0.032, 0.030, 0.028, 0.98) # Fondo profundo interior
const BG_PLATE        := Color(0.052, 0.048, 0.044, 0.97) # Placa de ventana principal
const BG_CARD         := Color(0.072, 0.066, 0.058, 0.94) # Tarjeta de stat / módulo
const BG_CARD_ALT     := Color(0.055, 0.051, 0.046, 0.88) # Fila alterna sutil
const BG_CARD_HOVER   := Color(0.110, 0.098, 0.084, 0.96) # Hover táctico
const BG_HEADER       := Color(0.042, 0.038, 0.033, 0.98) # Barra de cabecera
const BG_INSET        := Color(0.025, 0.023, 0.021, 0.97) # Pozo empotrado (barras/slots)

const GOLD_BRIGHT     := Color(0.84, 0.72, 0.48, 1.0)     # Brillo de bisel bronce claro
const GOLD_PRIMARY    := Color(0.60, 0.48, 0.30, 1.0)     # Bronce envejecido principal
const GOLD_MUTED      := Color(0.38, 0.30, 0.20, 0.90)    # Borde bronce discreto
const GOLD_DARK       := Color(0.19, 0.15, 0.10, 0.96)    # Sombra de forja
const GOLD_GLOW       := Color(0.72, 0.56, 0.30, 0.18)    # Resplandor sutil

const STEEL_LIGHT     := Color(0.42, 0.39, 0.35, 0.90)    # Canto de hierro gastado
const STEEL_MID       := Color(0.24, 0.21, 0.18, 0.92)    # Borde metálico secundario
const STEEL_DARK      := Color(0.13, 0.11, 0.095, 0.95)   # Separador discreto

const TEXT_TITLE      := Color(0.90, 0.83, 0.69, 1.0)     # Pergamino/oro viejo para títulos
const TEXT_PRIMARY    := Color(0.91, 0.89, 0.85, 1.0)     # Marfil cálido legible
const TEXT_SECONDARY  := Color(0.68, 0.65, 0.60, 1.0)     # Ceniza clara para etiquetas
const TEXT_MUTED      := Color(0.48, 0.45, 0.41, 1.0)     # Metadatos

const DANGER_BG       := Color(0.20, 0.08, 0.07, 0.94)
const DANGER_BORDER   := Color(0.58, 0.24, 0.20, 0.90)
const DANGER_TEXT     := Color(0.94, 0.48, 0.42, 1.0)

# --- ASSETS PROPIOS DEL PROYECTO ---
const TEX_CLOSE_BTN      := "res://assets/UI/btn_close_forged.png"
const TEX_FRAME_GOLD     := "res://assets/Skills/Marco Contenedor Dorado.png"
const TEX_FRAME_STEEL    := "res://assets/Skills/Marco Contenedor.png"
const TEX_RING_KEYSTONE  := "res://assets/Talentos/Marcos/MarcoKeystone.png"
const TEX_RING_NOTABLE   := "res://assets/Talentos/Marcos/MarcoNotable.png"
const TEX_RING_SMALL     := "res://assets/Talentos/Marcos/MarcoPequeno.png"

const ICON_HP_SHIELD     := "res://assets/Talentos/Iconos/stat_vida_escudo.png"
const ICON_DAMAGE        := "res://assets/Talentos/Iconos/stat_dano.png"
const ICON_SPEED         := "res://assets/Talentos/Iconos/stat_velocidad.png"
const ICON_CAST          := "res://assets/Talentos/Iconos/stat_casteo.png"
const ICON_COOLDOWN      := "res://assets/Talentos/Iconos/stat_cooldown.png"
const ICON_ATTACK_ROOT   := "res://assets/Talentos/Iconos/raiz_ataque.png"
const ICON_DEFENSE_ROOT  := "res://assets/Talentos/Iconos/raiz_defensa.png"
const ICON_KEY_BATTERY   := "res://assets/Talentos/Iconos/ks_bateria_viva.png"
const ICON_KEY_CANNON    := "res://assets/Talentos/Iconos/ks_canon_cristal.png"

const SHADER_PANEL_PATH  := "res://scripts/ui/shaders/ui_forged_panel.gdshader"

# Caches estáticos para no duplicar recursos en memoria
static var _tex_cache: Dictionary = {}
static var _shader_cache: Shader = null
static var _theme_cache: Theme = null
static var _font_display: FontVariation = null
static var _font_semibold: FontVariation = null


static func get_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _tex_cache.has(path):
		return _tex_cache[path]
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			_tex_cache[path] = res
			return res
	return null


static func get_panel_shader() -> Shader:
	if _shader_cache != null:
		return _shader_cache
	if ResourceLoader.exists(SHADER_PANEL_PATH):
		var s = load(SHADER_PANEL_PATH)
		if s is Shader:
			_shader_cache = s
	return _shader_cache


static func make_panel_shader_material(
	base_col: Color = BG_PLATE,
	top_col: Color = Color(0.112, 0.100, 0.084, 0.97),
	patina_col: Color = Color(0.46, 0.37, 0.24, 0.045)
) -> ShaderMaterial:
	var sh := get_panel_shader()
	if sh == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("base_color", base_col)
	mat.set_shader_parameter("top_tint", top_col)
	mat.set_shader_parameter("patina_color", patina_col)
	return mat


# --- BOTÓN 'X' DE CIERRE UNIFICADO FORJADO (Usado en todos los menús del juego) ---
static func style_close_button(btn: Button, size_px: float = 26.0, tip: String = "Cerrar (ESC)") -> Button:
	if not is_instance_valid(btn):
		return btn
	btn.text = ""
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(size_px, size_px)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.modulate = Color.WHITE
	btn.expand_icon = true
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var tex := get_texture(TEX_CLOSE_BTN)
	if tex != null:
		btn.icon = tex
		var sb_n := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", sb_n)
		btn.add_theme_stylebox_override("focus", sb_n)

		var sb_h := StyleBoxFlat.new()
		sb_h.bg_color = Color(0.95, 0.78, 0.42, 0.18)
		sb_h.border_color = Color(0.92, 0.78, 0.48, 0.75)
		sb_h.set_border_width_all(1)
		sb_h.set_corner_radius_all(2)
		btn.add_theme_stylebox_override("hover", sb_h)

		var sb_p := StyleBoxFlat.new()
		sb_p.bg_color = Color(0.0, 0.0, 0.0, 0.35)
		sb_p.border_color = GOLD_BRIGHT
		sb_p.set_border_width_all(1)
		sb_p.set_corner_radius_all(2)
		btn.add_theme_stylebox_override("pressed", sb_p)
	else:
		btn.text = "X"
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", GOLD_BRIGHT)
		btn.add_theme_stylebox_override("normal", make_icon_button_style(false, false, false))
		btn.add_theme_stylebox_override("hover", make_icon_button_style(false, true, false))
		btn.add_theme_stylebox_override("pressed", make_icon_button_style(false, true, true))
	return btn


static func make_close_button(on_pressed: Callable = Callable(), size_px: float = 26.0, tip: String = "Cerrar (ESC)") -> Button:
	var btn := Button.new()
	style_close_button(btn, size_px, tip)
	if on_pressed.is_valid():
		btn.pressed.connect(on_pressed)
	return btn


# --- TIPOGRAFÍA AAA COMPATIBLE CON PC / WEB / ANDROID Y SettingsManager ---
static func _ensure_fonts() -> void:
	if _font_display != null:
		return
	var base_font: Font = ThemeDB.fallback_font
	_font_display = FontVariation.new()
	_font_display.base_font = base_font
	_font_display.variation_embolden = 0.42
	_font_display.spacing_glyph = 2

	_font_semibold = FontVariation.new()
	_font_semibold.base_font = base_font
	_font_semibold.variation_embolden = 0.30
	_font_semibold.spacing_glyph = 0


static func get_display_font() -> Font:
	_ensure_fonts()
	return _font_display


static func get_semibold_font() -> Font:
	_ensure_fonts()
	return _font_semibold


# Construye un Theme reutilizable con variaciones para que SettingsManager
# pueda activar/desactivar bold_menus y escalar font_size_menus sin romper el estilo.
static func get_theme() -> Theme:
	if _theme_cache != null:
		return _theme_cache
	_ensure_fonts()
	var t := Theme.new()

	# Variaciones de Label
	t.set_type_variation("ForgedTitle", "Label")
	t.set_font("font", "ForgedTitle", _font_display)
	t.set_color("font_color", "ForgedTitle", TEXT_TITLE)
	t.set_color("font_shadow_color", "ForgedTitle", Color(0.0, 0.0, 0.0, 0.75))
	t.set_constant("shadow_offset_x", "ForgedTitle", 0)
	t.set_constant("shadow_offset_y", "ForgedTitle", 1)

	t.set_type_variation("ForgedValue", "Label")
	t.set_font("font", "ForgedValue", _font_semibold)
	t.set_color("font_color", "ForgedValue", TEXT_PRIMARY)
	t.set_color("font_shadow_color", "ForgedValue", Color(0.0, 0.0, 0.0, 0.65))
	t.set_constant("shadow_offset_x", "ForgedValue", 0)
	t.set_constant("shadow_offset_y", "ForgedValue", 1)

	t.set_type_variation("ForgedSection", "Label")
	t.set_font("font", "ForgedSection", _font_display)
	t.set_color("font_color", "ForgedSection", GOLD_BRIGHT)
	t.set_color("font_shadow_color", "ForgedSection", Color(0.0, 0.0, 0.0, 0.70))
	t.set_constant("shadow_offset_y", "ForgedSection", 1)

	# Scrollbar delgado en bronce/acero (estilo RPG moderno, sin barra gris fea de Godot)
	var sb_scroll_track := StyleBoxFlat.new()
	sb_scroll_track.bg_color = Color(0.03, 0.04, 0.055, 0.75)
	sb_scroll_track.set_corner_radius_all(3)
	sb_scroll_track.content_margin_left = 3
	sb_scroll_track.content_margin_right = 3

	var sb_grabber := StyleBoxFlat.new()
	sb_grabber.bg_color = Color(0.54, 0.43, 0.21, 0.75)
	sb_grabber.border_color = Color(0.85, 0.68, 0.30, 0.55)
	sb_grabber.set_border_width_all(1)
	sb_grabber.set_corner_radius_all(3)

	var sb_grabber_hl := StyleBoxFlat.new()
	sb_grabber_hl.bg_color = Color(0.76, 0.60, 0.26, 0.92)
	sb_grabber_hl.border_color = GOLD_BRIGHT
	sb_grabber_hl.set_border_width_all(1)
	sb_grabber_hl.set_corner_radius_all(3)

	t.set_stylebox("scroll", "VScrollBar", sb_scroll_track)
	t.set_stylebox("grabber", "VScrollBar", sb_grabber)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grabber_hl)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grabber_hl)

	# Tooltip nativo forjado (para desglose de stats al estilo PoE)
	var sb_tip := StyleBoxFlat.new()
	sb_tip.bg_color = Color(0.035, 0.043, 0.060, 0.97)
	sb_tip.border_color = GOLD_PRIMARY
	sb_tip.border_width_left = 1
	sb_tip.border_width_right = 1
	sb_tip.border_width_bottom = 1
	sb_tip.border_width_top = 2
	sb_tip.set_corner_radius_all(4)
	sb_tip.shadow_color = Color(0.0, 0.0, 0.0, 0.80)
	sb_tip.shadow_size = 14
	sb_tip.shadow_offset = Vector2(0, 4)
	sb_tip.content_margin_left = 12
	sb_tip.content_margin_right = 12
	sb_tip.content_margin_top = 9
	sb_tip.content_margin_bottom = 9
	t.set_stylebox("panel", "TooltipPanel", sb_tip)
	t.set_color("font_color", "TooltipLabel", TEXT_PRIMARY)
	t.set_font_size("font_size", "TooltipLabel", 11)

	# --- BOTONES FORJADOS (Coherentes con el botón X de hierro y bronce envejecido) ---
	var sb_btn_n := StyleBoxFlat.new()
	sb_btn_n.bg_color = Color(0.088, 0.080, 0.070, 0.96)
	sb_btn_n.border_color = Color(0.46, 0.37, 0.24, 0.88)
	sb_btn_n.border_width_left = 1
	sb_btn_n.border_width_right = 1
	sb_btn_n.border_width_top = 1
	sb_btn_n.border_width_bottom = 2
	sb_btn_n.set_corner_radius_all(3)
	sb_btn_n.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb_btn_n.shadow_size = 4
	sb_btn_n.shadow_offset = Vector2(0, 1)
	sb_btn_n.content_margin_left = 10
	sb_btn_n.content_margin_right = 10
	sb_btn_n.content_margin_top = 5
	sb_btn_n.content_margin_bottom = 5

	var sb_btn_h := sb_btn_n.duplicate()
	sb_btn_h.bg_color = Color(0.145, 0.125, 0.098, 0.98)
	sb_btn_h.border_color = Color(0.84, 0.72, 0.48, 0.95)
	sb_btn_h.shadow_color = Color(0.75, 0.58, 0.30, 0.22)
	sb_btn_h.shadow_size = 6

	var sb_btn_p := sb_btn_n.duplicate()
	sb_btn_p.bg_color = Color(0.055, 0.048, 0.040, 0.99)
	sb_btn_p.border_color = GOLD_BRIGHT
	sb_btn_p.border_width_top = 2
	sb_btn_p.border_width_bottom = 1

	var sb_btn_d := sb_btn_n.duplicate()
	sb_btn_d.bg_color = Color(0.048, 0.045, 0.042, 0.72)
	sb_btn_d.border_color = Color(0.24, 0.21, 0.18, 0.55)
	sb_btn_d.shadow_size = 0

	for btn_type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", btn_type, sb_btn_n)
		t.set_stylebox("hover", btn_type, sb_btn_h)
		t.set_stylebox("pressed", btn_type, sb_btn_p)
		t.set_stylebox("disabled", btn_type, sb_btn_d)
		t.set_stylebox("focus", btn_type, sb_btn_h)
		t.set_color("font_color", btn_type, TEXT_TITLE)
		t.set_color("font_hover_color", btn_type, Color(0.98, 0.93, 0.80, 1.0))
		t.set_color("font_pressed_color", btn_type, GOLD_BRIGHT)
		t.set_color("font_disabled_color", btn_type, TEXT_MUTED)

	# --- PESTAÑAS DE MENÚS Y SUBMENÚS (TabContainer / TabBar) ---
	var sb_tab_sel := make_tab_button_style(true, false)
	var sb_tab_unsel := make_tab_button_style(false, false)
	var sb_tab_hov := make_tab_button_style(false, true)
	var sb_tab_panel := StyleBoxFlat.new()
	sb_tab_panel.bg_color = Color(0.042, 0.039, 0.035, 0.92)
	sb_tab_panel.border_color = Color(GOLD_PRIMARY.r, GOLD_PRIMARY.g, GOLD_PRIMARY.b, 0.55)
	sb_tab_panel.set_border_width_all(1)
	sb_tab_panel.border_width_top = 2
	sb_tab_panel.set_corner_radius_all(3)
	sb_tab_panel.content_margin_left = 8
	sb_tab_panel.content_margin_right = 8
	sb_tab_panel.content_margin_top = 8
	sb_tab_panel.content_margin_bottom = 8

	for tab_type in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", tab_type, sb_tab_sel)
		t.set_stylebox("tab_unselected", tab_type, sb_tab_unsel)
		t.set_stylebox("tab_hovered", tab_type, sb_tab_hov)
		t.set_stylebox("tab_focus", tab_type, sb_tab_sel)
		t.set_color("font_selected_color", tab_type, GOLD_BRIGHT)
		t.set_color("font_unselected_color", tab_type, TEXT_SECONDARY)
		t.set_color("font_hovered_color", tab_type, TEXT_TITLE)
	t.set_stylebox("panel", "TabContainer", sb_tab_panel)

	# --- CAMPOS DE TEXTO Y POPUPS ---
	var sb_input := StyleBoxFlat.new()
	sb_input.bg_color = BG_INSET
	sb_input.border_color = Color(STEEL_MID.r, STEEL_MID.g, STEEL_MID.b, 0.90)
	sb_input.set_border_width_all(1)
	sb_input.set_corner_radius_all(3)
	sb_input.content_margin_left = 8
	sb_input.content_margin_right = 8
	sb_input.content_margin_top = 4
	sb_input.content_margin_bottom = 4
	var sb_input_f := sb_input.duplicate()
	sb_input_f.border_color = GOLD_BRIGHT
	t.set_stylebox("normal", "LineEdit", sb_input)
	t.set_stylebox("focus", "LineEdit", sb_input_f)
	t.set_color("font_color", "LineEdit", TEXT_PRIMARY)

	var sb_popup := StyleBoxFlat.new()
	sb_popup.bg_color = BG_PLATE
	sb_popup.border_color = GOLD_PRIMARY
	sb_popup.set_border_width_all(1)
	sb_popup.set_corner_radius_all(4)
	t.set_stylebox("panel", "PopupMenu", sb_popup)
	t.set_color("font_color", "PopupMenu", TEXT_PRIMARY)
	t.set_color("font_hover_color", "PopupMenu", GOLD_BRIGHT)

	_theme_cache = t
	return _theme_cache


# --- GENERADORES DE STYLEBOXES REUTILIZABLES ---

static func make_window_stylebox() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_PLATE
	sb.border_color = Color(GOLD_PRIMARY.r, GOLD_PRIMARY.g, GOLD_PRIMARY.b, 0.88)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.78)
	sb.shadow_size = 24
	sb.shadow_offset = Vector2(0, 4)
	return sb


static func make_header_stylebox() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_HEADER
	sb.border_width_bottom = 1
	sb.border_width_top = 1
	sb.border_color = Color(GOLD_PRIMARY.r, GOLD_PRIMARY.g, GOLD_PRIMARY.b, 0.55)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


static func apply_window_theme(window_panel: Control, header_bar: Control = null, title_lbl: Label = null) -> void:
	if is_instance_valid(window_panel):
		window_panel.theme = get_theme()
		window_panel.add_theme_stylebox_override("panel", make_window_stylebox())
	if is_instance_valid(header_bar):
		header_bar.add_theme_stylebox_override("panel", make_header_stylebox())
	if is_instance_valid(title_lbl):
		title_lbl.theme_type_variation = &"ForgedTitle"
		title_lbl.add_theme_color_override("font_color", TEXT_TITLE)


static func make_card_style(accent: Color = GOLD_MUTED, bg: Color = BG_CARD, left_accent_width: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	sb.border_width_left = left_accent_width
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.40)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func make_tab_button_style(active: bool, hover: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.12, 0.10, 0.065, 0.96)
		sb.border_color = GOLD_BRIGHT
		sb.border_width_top = 2
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 0
		sb.shadow_color = GOLD_GLOW
		sb.shadow_size = 6
	elif hover:
		sb.bg_color = Color(0.095, 0.11, 0.145, 0.92)
		sb.border_color = Color(GOLD_PRIMARY.r, GOLD_PRIMARY.g, GOLD_PRIMARY.b, 0.55)
		sb.border_width_top = 1
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	else:
		sb.bg_color = Color(0.048, 0.058, 0.078, 0.88)
		sb.border_color = Color(STEEL_MID.r, STEEL_MID.g, STEEL_MID.b, 0.70)
		sb.border_width_top = 1
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func make_icon_button_style(danger: bool = false, hover: bool = false, pressed: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if danger:
		sb.bg_color = Color(0.38, 0.10, 0.11, 0.96) if (hover or pressed) else DANGER_BG
		sb.border_color = Color(0.98, 0.42, 0.40, 0.95) if hover else DANGER_BORDER
	else:
		sb.bg_color = Color(0.14, 0.16, 0.21, 0.96) if hover else Color(0.075, 0.090, 0.120, 0.92)
		if pressed:
			sb.bg_color = Color(0.18, 0.15, 0.09, 0.98)
		sb.border_color = GOLD_BRIGHT if (hover or pressed) else Color(GOLD_MUTED.r, GOLD_MUTED.g, GOLD_MUTED.b, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


static func make_chip_style(accent: Color, bg_alpha: float = 0.20) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, clampf(bg_alpha + 0.55, 0.55, 0.92))
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


static func make_bar_bg_style(border_tint: Color = STEEL_MID) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_INSET
	sb.border_color = Color(border_tint.r, border_tint.g, border_tint.b, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	return sb


static func make_bar_fill_style(fill_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_color
	sb.border_color = Color(minf(1.0, fill_color.r + 0.25), minf(1.0, fill_color.g + 0.25), minf(1.0, fill_color.b + 0.25), 0.75)
	sb.border_width_top = 1
	sb.set_corner_radius_all(2)
	return sb


# Crea un icono enmarcado con los marcos reales de Skills/Talentos (Marco Contenedor / Dorado)
static func make_framed_icon(icon_path: String, size_px: float = 38.0, golden: bool = false, fallback_tint: Color = GOLD_PRIMARY) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(size_px, size_px)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.offset_left = 2.0
	bg.offset_top = 2.0
	bg.offset_right = -2.0
	bg.offset_bottom = -2.0
	bg.color = BG_VOID
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bg)

	var icon_tex := get_texture(icon_path)
	if icon_tex != null:
		var tr := TextureRect.new()
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 3.0
		tr.offset_top = 3.0
		tr.offset_right = -3.0
		tr.offset_bottom = -3.0
		tr.texture = icon_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(tr)
	else:
		var dot := ColorRect.new()
		dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		dot.offset_left = -size_px * 0.2
		dot.offset_top = -size_px * 0.2
		dot.offset_right = size_px * 0.2
		dot.offset_bottom = size_px * 0.2
		dot.color = fallback_tint
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(dot)

	var frame_tex := get_texture(TEX_FRAME_GOLD if golden else TEX_FRAME_STEEL)
	if frame_tex != null:
		var fr := TextureRect.new()
		fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fr.texture = frame_tex
		fr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fr.stretch_mode = TextureRect.STRETCH_SCALE
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(fr)

	return box


# Construye una fila de título ornamental estilo PoE (línea dorada + diamante central)
static func make_ornate_section_header(title_text: String, accent: Color = GOLD_PRIMARY, icon_path: String = "") -> Control:
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 4)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(row)

	if icon_path != "":
		var mini_icon := make_framed_icon(icon_path, 20.0, false, accent)
		row.add_child(mini_icon)
	else:
		var gem := _OrnamentDiamond.new()
		gem.accent_color = accent
		gem.custom_minimum_size = Vector2(10, 14)
		gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(gem)

	var lbl := Label.new()
	lbl.text = title_text.to_upper()
	lbl.theme_type_variation = &"ForgedSection"
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(
		lerpf(accent.r, 0.96, 0.45),
		lerpf(accent.g, 0.91, 0.45),
		lerpf(accent.b, 0.78, 0.45),
		1.0
	))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)

	var line := _OrnamentRule.new()
	line.accent_color = accent
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.custom_minimum_size = Vector2(20, 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)

	return wrap


# Mini rombo ornamental (reemplaza emojis en cabeceras)
class _OrnamentDiamond extends Control:
	var accent_color: Color = Color(0.82, 0.64, 0.25, 1.0)
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		var pts := PackedVector2Array([
			Vector2(c.x, c.y - r),
			Vector2(c.x + r, c.y),
			Vector2(c.x, c.y + r),
			Vector2(c.x - r, c.y)
		])
		draw_colored_polygon(pts, Color(accent_color.r, accent_color.g, accent_color.b, 0.85))
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.98, 0.88, 0.60, 0.95), 1.0, true)


# Línea ornamental desvanecida con marca metálica
class _OrnamentRule extends Control:
	var accent_color: Color = Color(0.82, 0.64, 0.25, 1.0)
	func _draw() -> void:
		var y := size.y * 0.5
		var w := size.x
		if w <= 4.0:
			return
		var steps := 10
		for i in range(steps):
			var t0 := float(i) / float(steps)
			var t1 := float(i + 1) / float(steps)
			var alpha := (1.0 - t0) * 0.62
			draw_line(
				Vector2(w * t0, y),
				Vector2(w * t1, y),
				Color(accent_color.r, accent_color.g, accent_color.b, alpha),
				1.2,
				true
			)
		# Pequeño remate vertical izquierdo
		draw_line(Vector2(1.0, y - 2.5), Vector2(1.0, y + 2.5), Color(accent_color.r, accent_color.g, accent_color.b, 0.85), 1.2)

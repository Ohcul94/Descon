extends RefCounted

# ==============================================================================
# StatColors.gd - Paleta Semántica Centralizada de Características, EXP y Monedas
# ==============================================================================
# Fuente única de verdad para toda la UI del juego (Tienda, Inventario, Baúl,
# Estadísticas, Talentos, Municiones, Ataque Básico, Crafteo, Misiones y HUD).
#
# Regla de diseño (estilo LoL / RPG moderno):
# - ROJO es EXCLUSIVO para negativo / disminuido / penalización / error / bloqueo.
# - Cada característica, EXP y cada moneda tiene un color propio e inconfundible.
# - Las Esferas físicas (Roja/Azul/Verde/Amarilla) conservan su identidad de objeto.
# ==============================================================================

# --- ESTADOS DEL SISTEMA (Semántica Universal) ---
const NEGATIVE: Color  = Color(0.94, 0.27, 0.27) # #EF4444 — Penalización, reducido, bloqueado, error, combate
const POSITIVE: Color  = Color(0.20, 0.83, 0.60) # #34D399 — OK, adquirido, equipado, requisito cumplido
const WARNING: Color   = Color(0.96, 0.62, 0.04) # #F59E0B — Advertencia no fatal / pendiente
const MUTED: Color     = Color(0.60, 0.66, 0.74) # #99A8BD — Texto secundario / inactivo
const UI_ACCENT: Color = Color(0.0, 0.85, 1.0)   # #00D9FF — Cabeceras y marcos tácticos

# --- CARACTERÍSTICAS / STATS ---
const ATTACK: Color   = Color(1.0, 0.55, 0.14)  # #FF8C24 — Ataque / Daño / Armas (Naranja estilo AD)
const CRIT: Color     = Color(0.98, 0.75, 0.14) # #FBBF24 — Crítico / Remate / Combos / Radio explosión
const HP: Color       = Color(0.13, 0.77, 0.37) # #22C55E — Vida / Casco (HP)
const HEAL: Color     = Color(0.29, 0.87, 0.50) # #4ADE80 — Curación / Regen. de Vida
const SHIELD: Color   = Color(0.22, 0.74, 0.97) # #38BDF8 — Escudo / Defensa / Regen. Escudo
const SPEED: Color    = Color(0.99, 0.88, 0.28) # #FDE047 — Velocidad / Movimiento / Motores
const COOLDOWN: Color = Color(0.65, 0.55, 0.98) # #A78BFA — Recarga (CD) / Cadencia / Casteo / Duración
const RANGE: Color    = Color(0.58, 0.77, 0.99) # #93C5FD — Alcance / Visión / Radar / Precisión
const SPECIAL: Color  = Color(0.82, 0.45, 0.98) # #D173FA — Extras / Robo de vida / Poder de Esferas / Utilidad especial

# --- PROGRESIÓN Y ECONOMÍA ---
const EXP: Color      = Color(0.89, 0.91, 0.94) # #E2E8F0 — Barra de Experiencia (Blanco Platino / Perla)
const EXP_TEXT: Color = Color(0.96, 0.97, 0.99) # #F5F8FC — Texto legible de EXP / Nivel (Perla brillante)
const HUBS: Color     = Color(1.0, 0.82, 0.25)  # #FFD140 — Moneda HUBS (Oro / Ámbar Metálico)
const OHCU: Color     = Color(0.96, 0.35, 0.82) # #F559D1 — Moneda OHCU (Magenta Cristal)


static func _normalize_key(raw: String) -> String:
	return raw.strip_edges().to_lower() \
		.replace("á", "a").replace("é", "e").replace("í", "i") \
		.replace("ó", "o").replace("ú", "u").replace("ü", "u") \
		.replace("ñ", "n")


# Color base de una estadística por clave técnica o etiqueta en español
static func color_for_stat(stat_key: String) -> Color:
	var k := _normalize_key(stat_key)
	# Soportar claves dinámicas de talentos tipo "ammo:laser:damage" o "skill:SK-ATK-01:cooldown"
	if k.contains(":"):
		var parts := k.split(":")
		if parts.size() >= 3:
			var attr := parts[2]
			if attr == "base" and parts[0] == "weapon":
				return ATTACK
			return color_for_stat(attr)

	match k:
		"atk", "attack", "atq", "dmg", "damage", "dano", "ataque", "dmgmod", "dmg_pct", "dmgpct", \
		"weapon", "weapons", "w", "base_dmg", "laser_dmg_pct", "weapon_equip_pct", \
		"basic_dmg_pct", "ammo_bonus_pct", "ignore_shield_pct", "bonus_slot_w":
			return ATTACK
		"crit", "critico", "crit_chance", "crit_dmg", "critchance", "critdmg", "finisher", \
		"remate", "basic_finisher_dmg_pct", "explosion", "explosionradius", "combo", "radius", "radio":
			return CRIT
		"hp", "vida", "casco", "hpmod", "hp_pct", "hppct", "hp_flat":
			return HP
		"heal", "cura", "curacion", "heal_pct", "healpct", "heal_pct_flat", \
		"healmod", "heal_amount", "hp_regen", "hpregen", "regen":
			return HEAL
		"sh", "shield", "escudo", "shieldmod", "shield_pct", "shieldpct", \
		"sh_pct", "shield_flat", "shield_regen", "shieldregen", "armor", "armor_pct", "armadura", \
		"shield_equip_pct", "s", "shields", "bonus_slot_s", "keystone_battery_pct":
			return SHIELD
		"vel", "speed", "velocidad", "speedmod", "speed_pct", "speedpct", \
		"speed_flat", "engine", "engines", "engine_equip_pct", "dash_distance", \
		"bulletspeed", "e", "bonus_slot_e":
			return SPEED
		"cd", "cooldown", "recarga", "cooldown_reduction", "cooldown_reduction_flat", \
		"cast", "casteo", "casttimems", "cast_time_reduction", "cast_time_reduction_flat", \
		"fire_rate_pct", "cadencia", "duration", "duracion", "taunt_duration", \
		"lifetime", "lifetimems", "combo_duration_pct":
			return COOLDOWN
		"range", "alcance", "vision", "minimap_range", "accuracy_pct", "precision", "radar":
			return RANGE
		"exp", "xp", "experiencia", "nivel", "level":
			return EXP_TEXT
		"hubs", "shop_discount", "repair_cost_reduction", "boss_loot_bonus":
			return HUBS
		"ohcu", "ohcu_kill_bonus":
			return OHCU
		"extra", "extras", "x", "siphon", "lifesteal", "sphere", "spheres", \
		"sphere_stats_pct", "ult_passive_pct", "basic_passive_power_pct", \
		"evasion", "evasion_pct", "stability", "estabilidad", "energy_efficiency", \
		"group_bonus", "amount", "efectividad":
			return SPECIAL
		_:
			if "ohcu" in k:
				return OHCU
			if "hubs" in k or "descuento" in k or "botin" in k or "loot" in k or "reparacion" in k:
				return HUBS
			if "exp" in k or "nivel" in k:
				return EXP_TEXT
			if "crit" in k or "remate" in k or "radio" in k:
				return CRIT
			if "dano" in k or "ataque" in k or "dmg" in k or "atk" in k or "weapon" in k or "arma" in k or "perforacion" in k:
				return ATTACK
			if "curacion" in k or "cura" in k or "heal" in k or "regen. vida" in k or "regen vida" in k:
				return HEAL
			if "hp" in k or "vida" in k or "casco" in k:
				return HP
			if "escudo" in k or "shield" in k or "sh_" in k or "armadura" in k or "armor" in k:
				return SHIELD
			if "velocidad" in k or "vel." in k or "speed" in k or "motor" in k or "engine" in k or "dash" in k:
				return SPEED
			if "cd" in k or "cooldown" in k or "recarga" in k or "cast" in k or "cadencia" in k or "duracion" in k or "time" in k:
				return COOLDOWN
			if "alcance" in k or "range" in k or "vision" in k or "radar" in k or "minimapa" in k or "precision" in k:
				return RANGE
			if "esfera" in k or "pasiva" in k or "robo" in k or "evasion" in k or "estabilidad" in k or "energia" in k or "ranura" in k or "escuadron" in k or "grupo" in k:
				return SPECIAL
			return UI_ACCENT


# Color para un modificador con signo:
# Si el valor es negativo (penalización/disminución) devuelve ROJO (NEGATIVE),
# salvo que `lower_is_better` sea true (ej: variación directa de cooldown o casteo).
static func color_for_mod(stat_key: String, value: float, lower_is_better: bool = false) -> Color:
	var is_bad := (value > 0.0) if lower_is_better else (value < 0.0)
	if is_bad:
		return NEGATIVE
	return color_for_stat(stat_key)


# Color de categoría de slot de equipamiento (w / s / e / x)
static func color_for_slot(slot_code: String) -> Color:
	match slot_code.strip_edges().to_lower():
		"w", "weapon", "weapons", "laser":
			return ATTACK
		"s", "shield", "shields":
			return SHIELD
		"e", "engine", "engines":
			return SPEED
		"x", "extra", "extras", "sphere":
			return SPECIAL
		_:
			return UI_ACCENT


# --- TIPOGRAFÍA Y RECUDROS UNIFICADOS (Estética seria / táctica) ---
const FONT_TITLE: int = 12
const FONT_BODY: int  = 10
const FONT_STAT: int  = 10
const FONT_META: int  = 9
const BG_OBSIDIAN: Color = Color(0.012, 0.022, 0.038, 0.97)
const TEXT_BODY: Color   = Color(0.84, 0.89, 0.95)
const TEXT_SUBTLE: Color = Color(0.60, 0.67, 0.76)

static func make_tooltip_style(accent_color: Color = UI_ACCENT) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_OBSIDIAN
	sb.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.78)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_width_top = 2
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	return sb


# Convierte un Color a cadena hexadecimal "#rrggbb" para etiquetas BBCode [color=#...]
static func hex(c: Color) -> String:
	return "#" + c.to_html(false)


# ==============================================================================
# RESALTADO SEMÁNTICO DE DESCRIPCIONES (BBCode limpio, sin sobrecargar)
# ==============================================================================
# Colorea únicamente términos de características/estados/monedas (y el valor
# numérico inmediatamente asociado), dejando el resto del texto en tono neutro.
static var _desc_rules: Array = []

static func _ensure_desc_rules() -> void:
	if not _desc_rules.is_empty():
		return
	var num_pref := "(?:[+-]?\\d+(?:[.,]\\d+)?%?\\s*(?:(?:de\\s+(?:tu\\s+|la\\s+|el\\s+|los\\s+|las\\s+|su\\s+)?)|(?:la\\s+|el\\s+|tu\\s+|su\\s+))?)?"
	var wb_l := "(?<![A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_])"
	var wb_r := "(?![A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_])"
	# Orden de prioridad: frases compuestas primero para evitar colisiones
	var raw_defs: Array = [
		# 1. Frases compuestas específicas
		[num_pref + "velocidad\\s+de\\s+casteo", COOLDOWN, true],
		[num_pref + "tiempo\\s+de\\s+cast(?:eo)?", COOLDOWN, true],
		[num_pref + "reducci[oó]n\\s+de\\s+(?:cd|enfriamiento|casteo)", COOLDOWN, true],
		[num_pref + "robo\\s+de\\s+vida", SPECIAL, false],
		[num_pref + "perforaci[oó]n\\s+de\\s+escudo", ATTACK, false],
		[num_pref + "regen(?:eraci[oó]n)?\\.?\\s+de\\s+escudo", SHIELD, false],
		[num_pref + "regen(?:eraci[oó]n)?\\.?\\s+de\\s+vida", HEAL, false],
		[num_pref + "vel\\.?\\s+de\\s+proyectil", SPEED, false],
		[num_pref + "velocidad\\s+de\\s+movimiento", SPEED, false],
		[num_pref + "rango\\s+de\\s+visi[oó]n", RANGE, false],
		[num_pref + "da[nñ]o\\s+(?:total|base|cr[ií]tico|verdadero|aumentado|adicional|continuo|en\\s+[aá]rea)", ATTACK, false],
		[num_pref + "escudo\\s+m[aá]ximo", SHIELD, false],
		[num_pref + "vida\\s+m[aá]xima", HP, false],
		# 2. Monedas y EXP
		[num_pref + "hubs", HUBS, false],
		[num_pref + "ohcu(?:lianos?)?", OHCU, false],
		[num_pref + "(?:exp|experiencia)", EXP_TEXT, false],
		# 3. Debuffs / penalizaciones (ROJO exclusivo)
		[num_pref + "(?:vulnerabilidad|ralentizaci[oó]n|ralentiza\\w*|sangrado|hemorragia|veneno|envenena\\w*|aturde\\w*|aturdimiento|silencia\\w*|inmoviliza\\w*)", NEGATIVE, true],
		# 4. Características individuales
		[num_pref + "(?:da[nñ]o|ataque|atq|dmg)", ATTACK, false],
		[num_pref + "(?:remate|cr[ií]tic[oa]s?)", CRIT, false],
		[num_pref + "(?:curaci[oó]n|curar|cura|curativo|regeneraci[oó]n)", HEAL, false],
		[num_pref + "(?:vida|casco|hp)", HP, false],
		[num_pref + "(?:escudos?|armadura)", SHIELD, false],
		[num_pref + "(?:velocidad|vel\\.)", SPEED, false],
		[num_pref + "(?:enfriamientos?|cooldowns?|recarga|cadencia|casteo|cd)", COOLDOWN, true],
		[num_pref + "(?:alcance|visi[oó]n|precisi[oó]n)", RANGE, false],
	]
	for item in raw_defs:
		var rx := RegEx.new()
		var err := rx.compile("(?i)" + wb_l + "(?:" + str(item[0]) + ")" + wb_r)
		if err == OK:
			_desc_rules.append({
				"rx": rx,
				"color": item[1] as Color,
				"lower_is_better": bool(item[2])
			})


static func highlight_description(raw_text: String) -> String:
	if raw_text.is_empty():
		return ""
	_ensure_desc_rules()

	# Respetar tags BBCode existentes para no insertar etiquetas dentro de [...]
	var occupied: Array = [] # Array[Vector2i] con rangos [start, end)
	var i := 0
	var n := raw_text.length()
	while i < n:
		if raw_text[i] == "[":
			var close := raw_text.find("]", i + 1)
			if close != -1:
				occupied.append(Vector2i(i, close + 1))
				i = close + 1
				continue
		i += 1

	var spans: Array = [] # [{start, end, hex}]
	for rule in _desc_rules:
		var rx: RegEx = rule["rx"]
		var base_col: Color = rule["color"]
		var lower_ok: bool = rule["lower_is_better"]
		for m in rx.search_all(raw_text):
			var s := m.get_start()
			var e := m.get_end()
			if e <= s:
				continue
			var overlaps := false
			for r in occupied:
				if s < r.y and e > r.x:
					overlaps = true
					break
			if overlaps:
				continue
			occupied.append(Vector2i(s, e))
			var matched_str := raw_text.substr(s, e - s)
			var col := base_col
			if not lower_ok and matched_str.begins_with("-"):
				col = NEGATIVE
			spans.append({"start": s, "end": e, "hex": hex(col)})

	if spans.is_empty():
		return raw_text

	spans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["start"]) < int(b["start"])
	)

	var out := ""
	var cursor := 0
	for sp in spans:
		var s: int = sp["start"]
		var e: int = sp["end"]
		if s > cursor:
			out += raw_text.substr(cursor, s - cursor)
		out += "[color=" + str(sp["hex"]) + "]" + raw_text.substr(s, e - s) + "[/color]"
		cursor = e
	if cursor < n:
		out += raw_text.substr(cursor)
	return out


# Crea un RichTextLabel ligero para descripciones coloreadas semánticamente
static func create_desc_label(
	raw_text: String,
	font_size: int = 10,
	base_color: Color = Color(0.84, 0.89, 0.95),
	centered: bool = false
) -> RichTextLabel:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.selection_enabled = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.add_theme_font_size_override("normal_font_size", font_size)
	rtl.add_theme_font_size_override("bold_font_size", font_size)
	rtl.add_theme_font_size_override("italics_font_size", font_size)
	rtl.add_theme_color_override("default_color", base_color)
	var highlighted := highlight_description(raw_text)
	rtl.text = ("[center]" + highlighted + "[/center]") if centered else highlighted
	return rtl

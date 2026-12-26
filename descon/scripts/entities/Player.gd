extends Entity

# Precargas estáticas para optimización de rendimiento (v313.3)
const SKILL_CONTROLLER_SCRIPT = preload("res://scripts/systems/SkillController.gd")
const SLEEP_AURA_SCRIPT = preload("res://VFX/scripts/visuals/SleepAuraVisual.gd")
const SLEEP_ZZ_SCRIPT = preload("res://VFX/scripts/visuals/SleepZZVisual.gd")

# Player.gd (Controlador Maestro v69.45 - FULL STABILITY RECOVERY)
# Saneado y corregido para evitar errores de parseo y autodaño.

@export var acceleration: float = 1200.0
@export var friction: float = 800.0

var last_sent_pos = Vector2.ZERO
var sync_timer = 0.0
const SYNC_INTERVAL = 0.05 
var save_timer = 0.0
const SAVE_INTERVAL = 10.0

signal stats_changed(p_data)
signal shoot_fired(p_data)
signal basic_attack_changed

var is_moving = false
var autopilot_enabled: bool = false
var is_autopilot_active: bool:
	get:
		return autopilot_enabled
	set(v):
		autopilot_enabled = v

var hubs: int = 0
var ohculianos: int = 0
var inventory: Array = []
var equipped: Dictionary = {"w": [], "s": [], "e": [], "x": []}
var extra_slots: Dictionary = {"w": 0, "s": 0, "e": 0}
var owned_ships: Array = [1]
var base_laser_damage: float = 0.0
var level: int = 1
var current_exp: float = 0.0
var next_level_exp: float = 1000.0
var skill_points: int = 0
# v300.80: skill_tree delegado totalmente al TalentSystem.gd

var ammo: Dictionary = {
	"laser": [1000],
	"missile": [50],
	"mine": [10],
	"melee": [0],
	"heal": [0],
	"siphon": [0],
	"emp": [0],
	"electron": [0]
}
var selected_ammo: Dictionary = {
	"laser": 0,
	"missile": 0,
	"mine": 0,
	"melee": 0,
	"heal": 0,
	"siphon": 0,
	"emp": 0,
	"electron": 0
}
var ammo_slots: Array = ["laser", "missile"]
var equipped_ultimate: String = ""
var ultimate_passive_active: bool = false
var ult_damage_buff_pct: float = 0.0

# ==== SISTEMA DE ATAQUE BÁSICO + PASIVA ÚNICA ====
var equipped_basic_style: String = "melee_sable"
var equipped_basic_passive: String = ""
var basic_attack_cd: float = 0.0
var basic_attack_max_cd: float = 0.5
var basic_combo_step: int = 0
var basic_combo_length: int = 3
var basic_required_hits: int = 2
var basic_finisher_ready: bool = false
var basic_combo_expires_at_ms: int = 0
var basic_passive_trigger_label: String = ""
var basic_passive_trigger_until_ms: int = 0

func save_ammo_slots_local():
	var f = ConfigFile.new()
	f.set_value("hud", "ammo_slots", ammo_slots)
	var filename = "user://ammo_slots.cfg"
	if username != "" and username != "Piloto":
		filename = "user://ammo_slots_" + username + ".cfg"
	f.save(filename)

func load_ammo_slots_local():
	var f = ConfigFile.new()
	var filename = "user://ammo_slots.cfg"
	if username != "" and username != "Piloto":
		filename = "user://ammo_slots_" + username + ".cfg"
	if f.load(filename) == OK:
		ammo_slots = f.get_value("hud", "ammo_slots", ["laser", "missile"])
	if typeof(ammo_slots) != TYPE_ARRAY:
		ammo_slots = ["laser", "missile"]
	# Migración segura de 3 slots a 2 slots (el slot 3 pasa a ser Definitiva/Keystone)
	if ammo_slots.size() > 2:
		ammo_slots.resize(2)
		save_ammo_slots_local()
	while ammo_slots.size() < 2:
		ammo_slots.append("laser" if ammo_slots.is_empty() else "missile")

func set_ammo_slot(slot_idx: int, ammo_type: String):
	print("[PLAYER] set_ammo_slot convocado. SlotIdx: ", slot_idx, " AmmoType: ", ammo_type, " slots_actuales: ", ammo_slots)
	if slot_idx >= 0 and slot_idx < ammo_slots.size():
		# v900.0: Reflejar visualmente el intercambio de slots
		for i in range(ammo_slots.size()):
			if i != slot_idx and ammo_slots[i] == ammo_type:
				ammo_slots[i] = "laser"
				print("[PLAYER] Munición ", ammo_type, " ya estaba en slot ", i, ". Se movió al slot ", slot_idx, ".")
		ammo_slots[slot_idx] = ammo_type
		# Guardar preferencia del usuario
		save_ammo_slots_local()
		_sync_ammo_slots_to_server()
		_emit_stats()
	else:
		print("[PLAYER] Error: slot_idx fuera de rango.")

func _sync_ammo_slots_to_server():
	if NetworkManager and NetworkManager.has_method("send_event"):
		NetworkManager.send_event("syncAmmoSlots", {"slots": ammo_slots})

var _is_initializing: bool = false # v269.170: Bloqueo de guardado durante login
var current_zone: int = 1
var vision_range: float = 1300.0
var _skill_controller: Node2D = null

# ==== SISTEMA DE CASTEO (Congela nave, apunta al tiro) ====
var is_casting: bool = false
var cast_duration: float = 0.0
var cast_elapsed: float = 0.0
var cast_type: String = "" # "ammo" o "skill"
var cast_payload: Dictionary = {}
var cast_angle: float = 0.0
var cast_start_pos: Vector2 = Vector2.ZERO
var _cast_visual_2d: Control = null
var _cast_visual_3d: Node3D = null
var _current_cast_color: Color = Color.WHITE
var _buffered_cast_action: Dictionary = {}
var _buffered_cast_time: float = 0.0
const CAST_BUFFER_WINDOW_MS: float = 500.0
var _remote_cast_active: bool = false
var _remote_cast_duration: float = 0.0
var _remote_cast_elapsed: float = 0.0
var _remote_cast_angle: float = 0.0

var _shake_amount: float = 0.0
var _shake_decay: float = 0.93
var _cam_node: Camera2D = null
var slow_points: float = 0.0
var slow_is_percentage: bool = false
var is_stunned: bool = false
var stun_timer: float = 0.0
var is_feared: bool = false
var fear_timer: float = 0.0
var fear_vector: Vector2 = Vector2.ZERO
var joystick_direction: Vector2 = Vector2.ZERO # v266.400

# v266.360: Temporizadores de efectos de estado para el HUD de Estados
var heal_timer: float = 0.0
var heal_stacks: int = 0
var dynamic_buff_meta: Dictionary = {}
var active_combo_charges: Dictionary = {}

# Buff de velocidad de la munición Electron
var electron_speed_buff_timer: float = 0.0
var electron_speed_buff_pct: float = 0.0
var electron_speed_buff_stacks: int = 0
var ult_speed_buff_timer: float = 0.0
var ult_speed_buff_pct: float = 0.0
var _base_calculated_speed: float = 0.0

# v410: Polimorfia (Cubito)
var is_polymorphed: bool = false
var poly_timer: float = 0.0
var poly_can_move: bool = false
var poly_can_use_skills: bool = true

# Raíces / Silencio (mecánica "enraizada")
# - root: solo bloquea MOVIMIENTO (los casteos y skills siguen permitidos).
# - silence: solo bloquea skills/casteos (el movimiento sigue permitido).
var is_rooted: bool = false
var root_timer: float = 0.0
var is_silenced: bool = false
var silence_timer: float = 0.0

# ==== DIMENSIÓN EXTRAÑA ====
var strange_dimension_timer: float = 0.0
var strange_dimension_config: Dictionary = {}
var strange_dimension_cc: bool = false  # Trigger CC para activación automática

func _ready():
	load_ammo_slots_local()
	super._ready() 
	add_to_group("player")
	target_position = global_position
	# Forzar ocultamiento en el inicio hasta que el login sea exitoso
	visible = false
	
	collision_layer = 1
	collision_mask = 2
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	
	_cam_node = get_node_or_null("Camera2D")
	if not _cam_node:
		_cam_node = get_viewport().get_camera_2d()
	
	if NetworkManager:
		NetworkManager.login_success.connect(_on_login_success)
		if NetworkManager.has_signal("cast_started"):
			NetworkManager.cast_started.connect(_on_remote_cast_started)
		if NetworkManager.has_signal("cast_cancelled"):
			NetworkManager.cast_cancelled.connect(_on_remote_cast_cancelled)
		NetworkManager.inventory_data.connect(_on_inventory_received)
		NetworkManager.slow_state.connect(_on_slow_state)
		NetworkManager.stun_state.connect(_on_stun_state)
		NetworkManager.root_state.connect(_on_root_state)
		NetworkManager.silence_state.connect(_on_silence_state)
		NetworkManager.environment_damaged.connect(_on_environment_damaged)
		NetworkManager.status_effects_sync.connect(_on_status_effects_sync)
		if not NetworkManager.config_updated.is_connected(_on_config_updated_recalc):
			NetworkManager.config_updated.connect(_on_config_updated_recalc)
		if not NetworkManager.connection_lost.is_connected(_on_connection_lost_player):
			NetworkManager.connection_lost.connect(_on_connection_lost_player)
		if NetworkManager.has_signal("ultimate_updated") and not NetworkManager.ultimate_updated.is_connected(_on_ultimate_updated):
			NetworkManager.ultimate_updated.connect(_on_ultimate_updated)
		if NetworkManager.has_signal("ultimate_triggered") and not NetworkManager.ultimate_triggered.is_connected(_on_ultimate_triggered):
			NetworkManager.ultimate_triggered.connect(_on_ultimate_triggered)
		if NetworkManager.has_signal("ultimate_cd_refund") and not NetworkManager.ultimate_cd_refund.is_connected(_on_ultimate_cd_refund):
			NetworkManager.ultimate_cd_refund.connect(_on_ultimate_cd_refund)
		if NetworkManager.has_signal("combo_triggered") and not NetworkManager.combo_triggered.is_connected(_on_combo_triggered):
			NetworkManager.combo_triggered.connect(_on_combo_triggered)
		if NetworkManager.has_signal("combo_ready") and not NetworkManager.combo_ready.is_connected(_on_combo_ready):
			NetworkManager.combo_ready.connect(_on_combo_ready)
		if NetworkManager.has_signal("combo_charges_sync") and not NetworkManager.combo_charges_sync.is_connected(_on_combo_charges_sync):
			NetworkManager.combo_charges_sync.connect(_on_combo_charges_sync)
		if NetworkManager.has_signal("combo_cooldown_refund") and not NetworkManager.combo_cooldown_refund.is_connected(_on_combo_cooldown_refund):
			NetworkManager.combo_cooldown_refund.connect(_on_combo_cooldown_refund)
		if NetworkManager.has_signal("basic_attack_updated") and not NetworkManager.basic_attack_updated.is_connected(_on_basic_attack_updated):
			NetworkManager.basic_attack_updated.connect(_on_basic_attack_updated)
		if NetworkManager.has_signal("basic_attack_performed") and not NetworkManager.basic_attack_performed.is_connected(_on_basic_attack_performed):
			NetworkManager.basic_attack_performed.connect(_on_basic_attack_performed)
		if NetworkManager.has_signal("basic_attack_hit") and not NetworkManager.basic_attack_hit.is_connected(_on_basic_attack_hit):
			NetworkManager.basic_attack_hit.connect(_on_basic_attack_hit)
	
	# v690.2: Si cambia una esfera, validar que las municiones equipadas sigan cumpliendo requisitos
	var sm_node = get_node_or_null("SpheresManager")
	if sm_node:
		if not sm_node.spheres_updated.is_connected(_validate_ammo_slot_requirements):
			sm_node.spheres_updated.connect(_validate_ammo_slot_requirements)
		if not sm_node.spheres_updated.is_connected(_validate_skill_slot_requirements):
			sm_node.spheres_updated.connect(_validate_skill_slot_requirements)
		if not sm_node.spheres_updated.is_connected(_recalculate_stats):
			sm_node.spheres_updated.connect(_recalculate_stats)
		if not sm_node.spheres_updated.is_connected(_validate_ultimate_slot_requirements):
			sm_node.spheres_updated.connect(_validate_ultimate_slot_requirements)
		if not sm_node.spheres_updated.is_connected(_refresh_ultimate_passive_local):
			sm_node.spheres_updated.connect(_refresh_ultimate_passive_local)
	
	_setup_skill_controller()

var _suppress_sphere_validation: bool = false

# v760.5: Quitar automáticamente habilidades equipadas que dejaron de cumplir requisitos
# (ej: se cambió/retiró una esfera de un color y la habilidad exigía N esferas de ese color).
func _validate_skill_slot_requirements():
	if _suppress_sphere_validation:
		return
	if not NetworkManager or not NetworkManager.has_method("check_equip_requirements"):
		return
	if not NetworkManager.get("quests_state_loaded"):
		return
	var sm_node = get_node_or_null("SpheresManager")
	if not sm_node or not "spheres_data" in sm_node:
		return
	for i in range(min(sm_node.spheres_data.size(), 4)):
		var slot_data = sm_node.spheres_data[i]
		var eq = slot_data.get("equipped")
		if eq == null: continue
		var sk_name = ""
		if typeof(eq) == TYPE_DICTIONARY:
			sk_name = str(eq.get("skill_name", eq.get("name", "")))
		elif "skill_name" in eq:
			sk_name = str(eq.skill_name)
		elif "name" in eq:
			sk_name = str(eq.name)
		if sk_name == "": continue

		var req_check = NetworkManager.check_equip_requirements("", sk_name)
		if not req_check.get("ok", true):
			print("[PLAYER] Habilidad desequipada del slot ", i + 1, " (", sk_name, "): ", req_check.get("msg", ""))
			NetworkManager.send_event("unequipSphere", {"sphereId": i})
			slot_data["equipped"] = null
			var disp_sk: String = GameConstants.get_skill_display_name(sk_name)
			NetworkManager.game_notification.emit({
				"msg": "⚠️ HABILIDAD DESEQUIPADA DEL SLOT " + str(i + 1) + ": " + disp_sk + " (" + str(req_check.get("msg", "requisitos no cumplidos")) + ")",
				"type": "warning"
			})
			var hud = get_tree().get_first_node_in_group("hud")
			if is_instance_valid(hud) and hud.has_method("update_skill_slots"):
				hud.update_skill_slots()

# v690.2: Quitar automáticamente municiones equipadas que dejaron de cumplir requisitos
# (ej: se cambió la esfera de un color y la munición exigía esferas de ese color).
# Avisa en el log del HUD qué se removió y por qué.
func _validate_ammo_slot_requirements():
	if not NetworkManager or not NetworkManager.has_method("check_equip_requirements"):
		return
	if not NetworkManager.get("quests_state_loaded"):
		return
	if ammo_slots.is_empty():
		return
	var removed := false
	for i in range(ammo_slots.size()):
		var a_type: String = str(ammo_slots[i])
		if a_type == "" or a_type == "laser":
			continue
		var tier = int(selected_ammo.get(a_type, 0))
		var req_check = NetworkManager.check_equip_requirements("", "", a_type, tier)
		if not req_check.get("ok", true):
			ammo_slots[i] = ""
			removed = true
			var a_name: String = _ammo_display_name(a_type)
			var reason: String = str(req_check.get("msg", "requisitos no cumplidos"))
			print("[PLAYER] Munición removida del slot ", i + 1, " (", a_name, "): ", reason)
			NetworkManager.game_notification.emit({
				"msg": "⚠️ MUNICIÓN REMOVIDA DEL SLOT " + str(i + 1) + ": " + a_name + " (" + reason + ")",
				"type": "error"
			})
	if removed:
		save_ammo_slots_local()
		_emit_stats()
		var hud = get_tree().get_first_node_in_group("hud")
		if is_instance_valid(hud) and hud.has_method("update_skill_slots"):
			hud.update_skill_slots()

func _on_config_updated_recalc(_cfg):
	if not NetworkManager or not NetworkManager.is_logged_in or not _has_synced_stats:
		return
	_recalculate_stats()
	_validate_ultimate_slot_requirements()
	_refresh_ultimate_passive_local()

func _on_environment_damaged(data: Dictionary):
	if in_strange_dimension or is_in_strange_dimension:
		return
	var dmg = float(data.get("damage", 0.0))
	if dmg > 0:
		# Detenemos la falsa regeneración local avisando a Godot que estamos en combate
		last_combat_time = Time.get_ticks_msec()

		var isLifeSteal = data.get("isLifeSteal", false)
		var is_true_damage = data.get("trueDamage", false)
		if is_true_damage:
			# v903.0: Daño verdadero (El Juicio del Coloso): ignora escudo y golpea HP.
			current_hp -= dmg
			if current_hp < 0: current_hp = 0
		elif isLifeSteal:
			# Robo de vida: bypass del escudo, daño directo a HP
			current_hp -= dmg
			if current_hp < 0: current_hp = 0
		else:
			# Aplicamos el daño visualmente para que las barras bajen al instante
			# (Evita el salto brusco cuando llega el vSync del servidor)
			if current_shield >= dmg:
				current_shield -= dmg
			else:
				current_hp -= (dmg - current_shield)
				current_shield = 0

			if current_hp < 0: current_hp = 0

		var isShieldDrain = data.get("isShield", false)
		var src = str(data.get("source", ""))
		var is_debuff = src == "debuff" or data.get("isDebuff", false)

		if is_true_damage:
			# Sentencia del Coloso: daño rojo intenso, sacudida fuerte y flash carmesí.
			_spawn_damage_text(str(int(dmg)), Color(1.0, 0.18, 0.12))
			apply_shake(6.0)
			_trigger_hit_flash(Color(1.0, 0.12, 0.05))
		elif isLifeSteal:
			# Robo de vida (life_steal): numero verde con signo negativo
			_spawn_damage_text("-" + str(int(dmg)), Color(0.2, 1.0, 0.35))
			apply_shake(1.0)
		elif isShieldDrain:
			# Robo de escudo (shield_steal): numero celeste con signo negativo
			_spawn_damage_text("-" + str(int(dmg)), Color(0.0, 0.9, 0.95))
			apply_shake(1.0)
		elif is_debuff:
			# Daño periódico por debuff (Veneno o Hemorragia):
			# Popup de daño coloreado según el debuff activo, sin sacudida fuerte ni hit-flash blanco para no despintar
			_last_debuff_popup_time = Time.get_ticks_msec()
			var dtype = str(data.get("debuffType", ""))
			var is_poison = dtype == "poison" or poison_timer > 0.0 or debuffs.has("poison") or status_effects.get("poisoned", false)
			var debuff_color = Color(0.4, 0.95, 0.4) if is_poison else Color(0.95, 0.25, 0.25)
			var display_dmg = max(1, int(round(dmg)))
			_spawn_damage_text(str(display_dmg), debuff_color)
		else:
			# Daño normal de impacto
			_spawn_damage_text(str(int(dmg)), Color.RED)
			apply_shake(2.0)
			# Hit-flash visible: naranja si es del cono, blanco en genérico
			if src == "cone_cast":
				_trigger_hit_flash(Color(1.0, 0.45, 0.1))
			else:
				_trigger_hit_flash()

		if not is_debuff and AudioManager and AudioManager.has_method("play_impact_sound"):
			var now_ms: int = Time.get_ticks_msec()
			if now_ms - _last_local_hit_ms > 150:
				var imp_kind: String = "hull"
				if is_true_damage:
					imp_kind = "crit"
				elif isLifeSteal or isShieldDrain:
					imp_kind = "siphon"
				elif current_shield > 0.0:
					imp_kind = "shield"
				AudioManager.play_impact_sound(imp_kind, global_position, false)

		if current_hp <= 0:
			die()

func _on_slow_state(data: Dictionary):
	if data.has("active"):
		if data.active:
			slow_points = data.get("amount", slow_points)
			slow_is_percentage = data.get("isPercentage", slow_is_percentage)
			slow_timer = float(data.get("duration", 3000.0)) / 1000.0
			set_debuff_timer("slow", slow_timer)
			if data.get("isSleep", false):
				_sleep_grace = 10.0
				_start_sleep_aura()
		else:
			slow_points = 0.0
			slow_is_percentage = false
			slow_timer = 0.0
			set_debuff_timer("slow", 0.0)
			_stop_sleep_aura()
		_emit_stats()

var _sleep_aura: Node2D = null
var _sleep_grace: float = 0.0

func _start_sleep_aura() -> void:
	if is_instance_valid(_sleep_aura):
		if _sleep_aura.has_method("start_aura"):
			_sleep_aura.start_aura()
		return
	if not SLEEP_AURA_SCRIPT:
		return
	var aura := Node2D.new()
	aura.set_script(SLEEP_AURA_SCRIPT)
	aura.name = "SleepAura"
	aura.z_index = 5
	aura.z_as_relative = true
	var target_parent = _vfx_container_2d if is_instance_valid(_vfx_container_2d) else (_ui_wrapper if is_instance_valid(_ui_wrapper) else self)
	target_parent.add_child(aura)
	if aura.has_method("start_aura"):
		aura.start_aura()
	_sleep_aura = aura

func _stop_sleep_aura() -> void:
	if is_instance_valid(_sleep_aura):
		if _sleep_aura.has_method("stop_aura"):
			_sleep_aura.stop_aura()
		_sleep_aura.queue_free()
		_sleep_aura = null

func _on_status_effects_sync(data: Dictionary):
	if in_strange_dimension or is_in_strange_dimension:
		if data.has("stun") and stun_timer <= 0.0: data.erase("stun")
		if data.has("slow") and slow_timer <= 0.0: data.erase("slow")
		if data.has("bleed") and bleed_timer <= 0.0: data.erase("bleed")
		if data.has("poison") and poison_timer <= 0.0: data.erase("poison")
		if data.has("poly") and poly_timer <= 0.0: data.erase("poly")

	if is_casting and (data.has("stun") or data.has("slow") or data.has("poly")):
		# if any CC arrives during cast, cancel
		if float(data.get("stun", 0)) > 0 or float(data.get("poly", 0)) > 0:
			_cancel_cast("cc")
	if data.has("stun"):
		stun_timer = float(data.stun) / 1000.0
		set_debuff_timer("stun", stun_timer)
		# v413: Fallback visual - si el stun persiste dentro del contexto de sueño
		# (por si el evento stunState directo se perdió), activar/desactivar las Z.
		if _sleep_grace > 0.0:
			if stun_timer > 0.0:
				_start_sleep_zzz()
			else:
				_stop_sleep_zzz()
	if data.has("slow"):
		slow_timer = float(data.slow) / 1000.0
		set_debuff_timer("slow", slow_timer)
		status_effects["slowed"] = slow_timer > 0.0
		if slow_timer <= 0.0:
			slow_points = 0.0
			slow_is_percentage = false
			_stop_sleep_aura()
		_emit_stats()
	if data.has("stun"):
		stun_timer = float(data.stun) / 1000.0
		set_debuff_timer("stun", stun_timer)
		status_effects["stunned"] = stun_timer > 0.0
	if data.has("heal"):
		heal_timer = float(data.heal) / 1000.0
		heal_stacks = int(data.get("healStacks", 1))
		set_debuff_timer("heal", heal_timer, heal_stacks)
	if data.has("bleed"):
		bleed_timer = float(data.bleed) / 1000.0
		set_debuff_timer("bleed", bleed_timer)
		status_effects["bleeding"] = bleed_timer > 0.0
	if data.has("poison"):
		poison_timer = float(data.poison) / 1000.0
		set_debuff_timer("poison", poison_timer)
		status_effects["poisoned"] = poison_timer > 0.0
	if data.has("poly"):
		poly_timer = float(data.poly) / 1000.0
		is_polymorphed = poly_timer > 0.0
		if not is_polymorphed:
			poly_timer = 0.0
			poly_can_move = true
			poly_can_use_skills = true
			if not _has_any_status_color():
				modulate = Color.WHITE
		else:
			modulate = Color(0.7, 0.95, 1.0, 1.0)
			# v410.1: Restaurar flags de poly desde la sincronización periódica de estado
			if data.has("polyCanUseSkills"):
				poly_can_use_skills = str(data.polyCanUseSkills) == "true" or data.polyCanUseSkills == true
			if data.has("polyCanMove"):
				poly_can_move = str(data.polyCanMove) == "true" or data.polyCanMove == true
		set_debuff_timer("poly", poly_timer)
	if data.has("electronSpeedBuff"):
		var eb = data.electronSpeedBuff
		electron_speed_buff_timer = float(eb.get("duration", 0.0)) / 1000.0
		electron_speed_buff_pct = float(eb.get("pct", 15.0))
		electron_speed_buff_stacks = int(eb.get("stacks", 0))
		set_debuff_timer("electron_speed", electron_speed_buff_timer, electron_speed_buff_stacks)
		_recalculate_stats()
	if data.has("ultSpeedBuff"):
		var ub = data.ultSpeedBuff
		ult_speed_buff_timer = float(ub.get("duration", 0.0)) / 1000.0
		ult_speed_buff_pct = float(ub.get("pct", 0.0))
		set_debuff_timer("ult_speed", ult_speed_buff_timer)
		_recalculate_stats()
	_apply_synced_buffs(data)

func _apply_synced_buffs(data: Dictionary):
	for buff_key in ["ult_dmg", "ult_dr", "ult_cast", "ult_speed", "ambush", "reflect", "invul", "stealth", "turbo", "hyper_dash"]:
		if data.has(buff_key):
			set_debuff_timer(buff_key, float(data[buff_key]) / 1000.0)
	if data.has("ult_dmg"):
		if float(data["ult_dmg"]) > 0.0:
			if data.has("ultDmgPct"):
				ult_damage_buff_pct = float(data["ultDmgPct"])
			elif ult_damage_buff_pct <= 0.0:
				ult_damage_buff_pct = 25.0
		else:
			ult_damage_buff_pct = 0.0
	if data.has("ult_speed"):
		var us_sec: float = float(data["ult_speed"]) / 1000.0
		if us_sec > 0.0:
			var changed_us := ult_speed_buff_timer <= 0.0
			ult_speed_buff_timer = maxf(ult_speed_buff_timer, us_sec)
			if data.has("ultSpeedPct"):
				var next_pct := float(data["ultSpeedPct"])
				if absf(next_pct - ult_speed_buff_pct) > 0.01:
					ult_speed_buff_pct = next_pct
					changed_us = true
			elif ult_speed_buff_pct <= 0.0:
				ult_speed_buff_pct = 45.0
				changed_us = true
			if changed_us:
				_recalculate_stats()
		elif ult_speed_buff_timer > 0.0:
			ult_speed_buff_timer = 0.0
			ult_speed_buff_pct = 0.0
			_recalculate_stats()

func _on_stun_state(data: Dictionary):
	if data.has("active") and data.active:
		if is_casting:
			_cancel_cast("cc")
		if data.get("isFear", false):
			is_feared = true
			fear_timer = float(data.get("duration", 3000.0)) / 1000.0
			is_stunned = false
			is_moving = false
			autopilot_enabled = false
			joystick_direction = Vector2.ZERO
			
			set_debuff_timer("fear", fear_timer, 1)
			
			if velocity.length() > 10.0:
				fear_vector = -velocity.normalized()
			else:
				fear_vector = Vector2.RIGHT.rotated(rotation + PI)
				
			var tw = create_tween()
			tw.tween_property(self, "modulate", Color(0.9, 0.2, 0.2, 1.0), 0.2)
		else:
			is_stunned = true
			stun_timer = float(data.get("duration", 2000.0)) / 1000.0
			set_debuff_timer("stun", stun_timer)
			is_moving = false
			target_position = global_position
			velocity = Vector2.ZERO
			apply_shake(5.0)
			# Feedback visual: Azulado/Gris o violeta para Sueño (Sleep)
			var target_color = Color(0.8, 0.4, 1.0, 1.0) if data.get("isSleep", false) else Color(0.7, 0.7, 1.0, 1.0)
			var tw = create_tween()
			tw.tween_property(self, "modulate", target_color, 0.2)
			if data.get("isSleep", false):
				_sleep_grace = 10.0
				_start_sleep_zzz()
	else:
		is_stunned = false
		is_feared = false
		stun_timer = 0.0
		fear_timer = 0.0
		if not _has_any_status_color():
			modulate = Color.WHITE
		set_debuff_timer("fear", 0)
		set_debuff_timer("stun", 0)
		_stop_sleep_zzz()
	_emit_stats()

# Raíces: solo bloquea el MOVIMIENTO. Casteos y skills siguen funcionando.
func _on_root_state(data: Dictionary):
	if data.has("active") and data.active:
		is_rooted = true
		root_timer = float(data.get("duration", 3000.0)) / 1000.0
		set_debuff_timer("root", root_timer)
		# Cortar el movimiento en curso de inmediato (el input sigue disponible)
		is_moving = false
		autopilot_enabled = false
		target_position = global_position
		velocity = Vector2.ZERO
		joystick_direction = Vector2.ZERO
		apply_shake(3.0)
	else:
		_clear_root()
	_emit_stats()

func _clear_root():
	is_rooted = false
	root_timer = 0.0
	set_debuff_timer("root", 0.0)

# Silencio: bloquea skills/casteos. El movimiento sigue permitido.
func _on_silence_state(data: Dictionary):
	if data.has("active") and data.active:
		is_silenced = true
		silence_timer = float(data.get("duration", 3000.0)) / 1000.0
		set_debuff_timer("silence", silence_timer)
	else:
		_clear_silence()
	_emit_stats()

func _clear_silence():
	is_silenced = false
	silence_timer = 0.0
	set_debuff_timer("silence", 0.0)

var _sleep_zzz: Node2D = null

func _start_sleep_zzz() -> void:
	if is_instance_valid(_sleep_zzz):
		if _sleep_zzz.has_method("start_zzz"):
			_sleep_zzz.start_zzz()
		return
	if not SLEEP_ZZ_SCRIPT:
		return
	var zzz := Node2D.new()
	zzz.set_script(SLEEP_ZZ_SCRIPT)
	zzz.name = "SleepZZZ"
	zzz.z_index = 60
	zzz.z_as_relative = false
	# Adjuntar al wrapper de UI (misma capa que los números de daño) para
	# garantizar el render por encima de la nave.
	var target_parent = _ui_wrapper if is_instance_valid(_ui_wrapper) else self
	target_parent.add_child(zzz)
	if zzz.has_method("start_zzz"):
		zzz.start_zzz()
	_sleep_zzz = zzz

func _stop_sleep_zzz() -> void:
	if is_instance_valid(_sleep_zzz) and _sleep_zzz.has_method("stop_zzz"):
		_sleep_zzz.stop_zzz()

var _freeze_slow_val: float = 0.0 # v268.40: Ralentización ambiental independiente

func apply_freeze_slow(data: Dictionary):
	var duration = data.get("duration", 6000.0) / 1000.0
	var pct = float(data.get("slowPercentage", 0.0)) / 100.0
	var fixed = float(data.get("slowFixed", 0.0))
	
	# v268.45: Debug para verificar que los datos llegan bien
	
	# Calcular cuánto restamos (Basado en la velocidad actual para que el % sea real)
	var total_to_reduce = (speed * pct) + fixed
	_freeze_slow_val = total_to_reduce
	_emit_stats()

	await get_tree().create_timer(duration).timeout

	# Recuperar velocidad suavemente
	var tw = create_tween()
	tw.tween_property(self, "_freeze_slow_val", 0.0, 1.5).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_emit_stats)

func _setup_skill_controller():
	if SKILL_CONTROLLER_SCRIPT:
		_skill_controller = SKILL_CONTROLLER_SCRIPT.new()
		_skill_controller.name = "SkillController"
		add_child(_skill_controller)

func activate_strange_dimension(duration: float = 5.0) -> void:
	# Activar la Dimensión Extraña
	in_strange_dimension = true
	is_in_strange_dimension = true
	set_meta("strange_dimension_active", true)
	strange_dimension_timer = duration
	strange_dimension_config = {
		"duration": duration,
		"targets": { "enemies": true, "bosses": true, "players": false, "allies": false },
		"summonConfig": { "canSummon": true, "enemyTypes": [], "maxEnemies": 5 }
	}
	
	# v905: Ocultar o eliminar escudo visual activo (ej: esfera amarilla) sin perder invulnerabilidad
	if is_instance_valid(_active_shield_vfx):
		_active_shield_vfx.queue_free()
		_active_shield_vfx = null
		_active_shield_type = ""
	
	# Asegurar visibilidad del jugador en la dimensión
	visible = true
	if is_instance_valid(world_root_3d):
		world_root_3d.visible = true
	
	# VFX y tinte etéreo violeta sobre el jugador
	if has_method("play_skill_vfx"):
		play_skill_vfx("STRANGE_DIMENSION_PORTAL", duration)
	
	print("[PLAYER] Dimensión Extraña activada por ", duration, "s")

func _exit_strange_dimension() -> void:
	# Salir de la Dimensión Extraña
	in_strange_dimension = false
	is_in_strange_dimension = false
	strange_dimension_timer = 0.0
	strange_dimension_config = {}
	if has_meta("strange_dimension_active"):
		remove_meta("strange_dimension_active")
	
	# Restaurar apariencia normal
	if not _has_any_status_color():
		modulate = Color.WHITE
		if is_instance_valid(sprite):
			sprite.modulate = Color.WHITE
	if is_instance_valid(_3d_model):
		_apply_material_recursive(_3d_model, null, false)
		_apply_material_recursive(_3d_model, null, true)
	for s in _3d_spheres:
		if is_instance_valid(s):
			_apply_material_recursive(s, null, false)
			_apply_material_recursive(s, null, true)
	_current_applied_overlay = null
	_current_applied_next_pass = null
	_restore_default_overlay()
	
	# VFX de salida
	if has_method("play_skill_vfx"):
		play_skill_vfx("STRANGE_DIMENSION_EXIT", 0.0)
	
	print("[PLAYER] Saliendo de la Dimensión Extraña")
	_emit_stats()

func _unhandled_input(event):
	if is_casting and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_cancel_cast("manual")
		get_viewport().set_input_as_handled()
		return
	if is_casting and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel_cast("manual")
		get_viewport().set_input_as_handled()
		return
	if current_zone == 100:
		return
		
	# v226.50: Bloquear zoom si el mouse está sobre la UI (Evitar zoom al scrollear menús)
	if event is InputEventMouseButton:
		# v2.6: Bloqueo de SEGURIDAD para evitar click-through a cualquier menú abierto
		var ui_blocking = false
		var modal_groups = [
			"inventory_ui", "player_inventory_ui", "stats_ui", "player_stats_ui",
			"clan_ui", "player_clan_ui", "talents_ui", "player_talents_ui",
			"map_ui", "player_map_ui", "inspect_ui", "player_inspect_ui",
			"party_ui", "player_party_ui", "quests_ui", "player_quests_ui",
			"vault_ui", "trade_ui", "market_ui", "admin_panel_ui", "battlepass_ui",
			"camera_ui", "social_camera_ui"
		]
		for group in modal_groups:
			for node in get_tree().get_nodes_in_group(group):
				if not is_instance_valid(node) or not node.visible: continue
				if "window_panel" in node and is_instance_valid(node.window_panel) and node.window_panel.visible:
					if node.window_panel.get_global_rect().has_point(event.position):
						ui_blocking = true; break
				elif node is Control and node.mouse_filter == Control.MOUSE_FILTER_STOP and node.get_global_rect().has_point(event.position):
					ui_blocking = true; break
				elif node is CanvasLayer:
					for c in node.get_children():
						if c is Control and c.visible:
							if "window_panel" in c and is_instance_valid(c.window_panel) and c.window_panel.visible:
								if c.window_panel.get_global_rect().has_point(event.position):
									ui_blocking = true; break
							elif c.mouse_filter == Control.MOUSE_FILTER_STOP and c.get_global_rect().has_point(event.position):
								ui_blocking = true; break
					if ui_blocking: break
			if ui_blocking: break
		
		if ui_blocking: return

		if get_viewport().gui_get_hovered_control() != null:
			return
			
		# Procesar Movimiento (Click) - Con botón configurable según settings
		if event.pressed:
			var is_mobile = SettingsManager and SettingsManager.mobile_mode
			if not is_mobile:
				var move_btn = MOUSE_BUTTON_RIGHT
				if SettingsManager and SettingsManager.get("control_move_btn") == "LMB":
					move_btn = MOUSE_BUTTON_LEFT
				
				if event.button_index == move_btn:
					if is_casting:
						_cancel_cast("manual")
						return
					var map_node = get_tree().get_first_node_in_group("map")
					if is_instance_valid(map_node):
						if "mouse_world_pos_2d" in map_node:
							target_position = map_node.mouse_world_pos_2d
					is_moving = true; autopilot_enabled = false




func _physics_process(p_delta):
	# Evaluar visibilidad antes del retorno de red para mantener la nave oculta sin conexión inicial
	if not NetworkManager or not NetworkManager.is_logged_in or not _has_synced_stats:
		if visible:
			visible = false
		if is_instance_valid(world_root_3d):
			world_root_3d.visible = false
		if is_instance_valid(_ui_wrapper):
			_ui_wrapper.visible = false
		velocity = Vector2.ZERO
		return

	if current_hp <= 0 and not is_dead:
		die()
		return

	if current_zone != 100 and not visible and not is_dead:
		visible = true
			
	if not is_instance_valid(NetworkManager) or not NetworkManager.network_connected: 
		velocity = Vector2.ZERO
		return
	
	if current_zone == 100:
		if visible:
			visible = false
		velocity = Vector2.ZERO
		return
	else:
		pass
	
	# ==== DIMENSIÓN EXTRAÑA: Temporizador ====
	if in_strange_dimension:
		visible = true
		if is_instance_valid(world_root_3d):
			world_root_3d.visible = true
		if strange_dimension_timer > 0:
			strange_dimension_timer -= p_delta
			if strange_dimension_timer <= 0:
				_exit_strange_dimension()
	
	_handle_cooldowns(p_delta)
	# Remote cast tick
	if _remote_cast_active:
		_remote_cast_elapsed += p_delta
		var progR = clamp(_remote_cast_elapsed / max(0.01, _remote_cast_duration), 0.0, 1.0)
		_update_cast_visual(progR)
		rotation = lerp_angle(rotation, _remote_cast_angle, 0.25)
		if _remote_cast_elapsed >= _remote_cast_duration:
			_clear_remote_cast_visual()
	# Decrementar temporizadores de efectos de estado activos
	if slow_timer > 0.0:
		slow_timer = max(0.0, slow_timer - p_delta)
		if slow_timer <= 0.0:
			slow_points = 0.0
			slow_is_percentage = false
			set_debuff_timer("slow", 0.0)
			status_effects["slowed"] = false
			_stop_sleep_aura()
			_emit_stats()
	if heal_timer > 0.0:
		heal_timer = max(0.0, heal_timer - p_delta)
		if heal_timer <= 0.0:
			heal_stacks = 0
			set_debuff_timer("heal", 0.0)
	if bleed_timer > 0.0:
		bleed_timer = max(0.0, bleed_timer - p_delta)
		if bleed_timer <= 0.0:
			set_debuff_timer("bleed", 0.0)
			status_effects["bleeding"] = false
	if poison_timer > 0.0:
		poison_timer = max(0.0, poison_timer - p_delta)
		if poison_timer <= 0.0:
			set_debuff_timer("poison", 0.0)
			status_effects["poisoned"] = false
	if electron_speed_buff_timer > 0.0:
		electron_speed_buff_timer = max(0.0, electron_speed_buff_timer - p_delta)
		if electron_speed_buff_timer <= 0.0:
			electron_speed_buff_stacks = 0
			_recalculate_stats()
			set_debuff_timer("electron_speed", 0.0)
	if ult_speed_buff_timer > 0.0:
		ult_speed_buff_timer = maxf(0.0, ult_speed_buff_timer - p_delta)
		if ult_speed_buff_timer <= 0.0:
			ult_speed_buff_pct = 0.0
			_recalculate_stats()
			set_debuff_timer("ult_speed", 0.0)
	if not active_combo_charges.is_empty():
		var expired_pools := []
		for pid in active_combo_charges:
			var entry: Dictionary = active_combo_charges[pid]
			entry["time_left"] = maxf(0.0, float(entry.get("time_left", 0.0)) - p_delta)
			if entry["time_left"] <= 0.0:
				expired_pools.append(pid)
		for ep in expired_pools:
			active_combo_charges.erase(ep)
	if _sleep_grace > 0.0:
		_sleep_grace = max(0.0, _sleep_grace - p_delta)
		if _sleep_grace <= 0.0 and slow_timer <= 0.0:
			_stop_sleep_aura()
	
	# ==== CASTEO LOCAL: congelar y bloquear input/movimiento ====
	if is_casting:
		if not _is_player_typing():
			_handle_input()
		if _update_cast(p_delta):
			_update_shake(p_delta)
			_sync_with_server(p_delta)
			return
	
	if is_feared:
		fear_timer -= p_delta
		if fear_timer <= 0:
			is_feared = false
			if not _has_any_status_color():
				modulate = Color.WHITE
			set_debuff_timer("fear", 0.0)

	if is_stunned:
		stun_timer -= p_delta
		if stun_timer <= 0:
			is_stunned = false
			if not _has_any_status_color():
				modulate = Color.WHITE
			set_debuff_timer("stun", 0.0)
		_update_shake(p_delta)
		_sync_with_server(p_delta)
		return # Bloquear movimiento/acciones pero mantener sync de red y shake

	# v410: Polimorfia - Bloquear movimiento/habilidades según checks configurables
	if is_polymorphed:
		poly_timer -= p_delta
		if poly_timer <= 0:
			is_polymorphed = false
			_poly_authoritative = false
			poly_can_move = true
			poly_can_use_skills = true
			if not _has_any_status_color():
				modulate = Color.WHITE
			status_effects["polymorphed"] = false
			_force_clear_poly_visual()
			set_debuff_timer("poly", 0.0)
		else:
			_poly_authoritative = true
			status_effects["polymorphed"] = true
			# Si no puede moverse, bloquear desplazamiento, pero mantener sync de red y shake
			if not poly_can_move:
				if poly_can_use_skills and not _is_player_typing():
					_handle_input()
				_update_shake(p_delta)
				_sync_with_server(p_delta)
				return

	# Raíces (enraizada): bloquea SOLO el movimiento. Los casteos y skills siguen
	# funcionando, así que procesamos el input pero no aplicamos movimiento.
	if is_rooted:
		root_timer -= p_delta
		if root_timer <= 0.0:
			_clear_root()
		else:
			if not _is_player_typing():
				_handle_input()
			velocity = Vector2.ZERO
			target_position = global_position
			_update_shake(p_delta)
			_sync_with_server(p_delta)
			return
	
	if not _is_player_typing():
		_handle_input()
		
	_apply_movement()
	_update_shake(p_delta)
	_sync_with_server(p_delta)

var _cached_chat_ui: Node = null

func _is_player_typing() -> bool:
	if not is_instance_valid(_cached_chat_ui):
		_cached_chat_ui = get_tree().get_first_node_in_group("chat_ui")
	var focus_node = get_viewport().gui_get_focus_owner()
	return (is_instance_valid(_cached_chat_ui) and _cached_chat_ui.has_method("is_typing") and _cached_chat_ui.is_typing()) or (focus_node is LineEdit or focus_node is TextEdit)

enum Skill_Type { DIRECTIONAL, POINT_CLICK, AREA, INSTANT }

func _handle_input():
	# ==== DIMENSIÓN EXTRAÑA: Bloquear uso de habilidades (CC check) ====
	if strange_dimension_cc:
		return
	# Sistema de 7 Slots Unificados: 2 Municiones + 1 Definitiva (slot_3) + 4 Esferas (slot_4..7)
	if ammo_slots.size() >= 1:
		_handle_slot_input("slot_1", ammo_slots[0], -1)
	if ammo_slots.size() >= 2:
		_handle_slot_input("slot_2", ammo_slots[1], -1)
	_handle_slot_input("slot_3", "ultimate", -1)
	
	# Esferas (Slots 4 al 7) - v266.65: Auto-detección centralizada
	for i in range(4):
		var slot_name = "slot_" + str(i + 4)
		var s_id = "sphere_" + str(i)
		_handle_slot_input(slot_name, s_id, -1)
	
	# Ataque Básico dedicado (por defecto tecla A; 1 pulsación = 1 ataque y respeta CastMode: Quick / On Release / Normal)
	_handle_slot_input("basic_attack", "basic_attack", -1)
	
	# Quedarse quieto: cancela la navegación por click/autopilot
	if Input.is_action_just_pressed("stay_still"):
		stay_still()

# v420: Detener el movimiento actual (click, autopilot) y quedarse quieto
func stay_still():
	if is_casting:
		_cancel_cast("manual")
		return
	is_moving = false
	autopilot_enabled = false
	target_position = global_position
	velocity = Vector2.ZERO

func _handle_slot_input(action: String, skill_id: String, type: int):
	# Auto-crear acción si no existe para evitar errores
	if not InputMap.has_action(action): 
		InputMap.add_action(action)
		return

	if Input.is_action_just_pressed(action):
		if skill_id == "":
			_notify_skill_block("SIN MUNICIÓN EQUIPADA EN " + action.to_upper().replace("SLOT_", "SLOT "))
			return
		trigger_skill_by_id(skill_id, type)
	
	if Input.is_action_just_released(action):
		if _skill_controller.is_aiming and _skill_controller.current_skill.id == skill_id:
			if _skill_controller.config.get("cast_mode") == 1: # ON_RELEASE
				_skill_controller.execute_skill()

# v266.30: Método público para disparar desde el HUD (Celulares/Mouse)
func trigger_skill_by_id(skill_id: String, type: int = -1):
	if skill_id == "":
		_notify_skill_block("SIN MUNICIÓN EQUIPADA")
		return
	# v410: Bloqueo de habilidades por Polimorfia
	if is_polymorphed and not poly_can_use_skills:
		return

	# SILENCIO: bloquea habilidades/casteos, pero permite el ataque básico.
	if is_silenced and skill_id != "basic_attack":
		return
	
	# ==== DIMENSIÓN EXTRAÑA: Bloquear uso de habilidades normales (CC check) ====
	if strange_dimension_cc:
		return
	
	# v268.30: Bloqueo por Interferencia Ambiental
	if get_meta("skills_blocked", false):
		return

	# Avisar si es un slot de esfera o definitiva vacío (incluso en zona segura)
	if skill_id.begins_with("sphere_"):
		var eq_idx_pre = int(skill_id.replace("sphere_", ""))
		var eq_sm_pre = get_node_or_null("SpheresManager")
		var eq_sph_pre = eq_sm_pre.get_equipped_skill(eq_idx_pre) if eq_sm_pre else null
		if eq_sph_pre == null:
			_notify_skill_block("SIN HABILIDAD EQUIPADA EN SLOT " + str(eq_idx_pre + 4))
			return
	elif skill_id == "ultimate":
		if equipped_ultimate == "":
			_notify_skill_block("SIN DEFINITIVA EQUIPADA EN SLOT 3")
			return
	
	# Zona segura (Lobby): bloquear disparos de municiones y uso de habilidades
	if _is_safe_zone():
		_notify_safe_zone_block()
		return
	
	# Bloquear skills solo en modo paneo (cámara libre sin seguir al jugador)
	if get_node_or_null("/root/SettingsManager") and SettingsManager.cam_free_active and not SettingsManager.cam_free_orbit:
		return
		
	# v420: Slots bloqueados o vacíos NO generan apuntado ni círculo de rango
	if skill_id.begins_with("sphere_"):
		var eq_idx = int(skill_id.replace("sphere_", ""))
		var eq_sm = get_node_or_null("SpheresManager")
		var eq_sph = eq_sm.get_equipped_skill(eq_idx) if eq_sm else null
		if eq_sph == null:
			_notify_skill_block("SIN HABILIDAD EQUIPADA EN SLOT " + str(eq_idx + 4))
			return
		if NetworkManager and NetworkManager.has_method("check_sphere_slot_requirements"):
			var slot_check = NetworkManager.check_sphere_slot_requirements(eq_idx)
			if not slot_check.get("ok", true):
				_notify_skill_block("SLOT BLOQUEADO: " + str(slot_check.get("msg", "REQUISITOS NO CUMPLIDOS")))
				return
	elif skill_id in ["laser", "missile", "mine", "melee", "heal", "siphon", "emp", "electron"]:
		# v690.1: Validación de requisitos para TODOS los tipos de munición (antes solo laser/missile/mine)
		var eq_tier = selected_ammo.get(skill_id, 0)
		var eq_ammo_list = GameConstants.SHOP_ITEMS.ammo.get(skill_id, [])
		if eq_tier < 0 or eq_tier >= eq_ammo_list.size():
			_notify_skill_block("SIN MUNICIÓN EQUIPADA (" + _ammo_display_name(skill_id) + ")")
			return
		if NetworkManager and NetworkManager.has_method("check_equip_requirements"):
			var req_check = NetworkManager.check_equip_requirements("", "", skill_id, eq_tier)
			if not req_check.get("ok", true):
				_notify_skill_block("MUNICIÓN BLOQUEADA: " + str(req_check.get("msg", "REQUISITOS NO CUMPLIDOS")))
				return
		var own_ammo: Array = ammo.get(skill_id, [])
		if eq_tier >= own_ammo.size() or int(own_ammo[eq_tier]) <= 0:
			_notify_skill_block("SIN MUNICIÓN (" + _ammo_display_name(skill_id) + ") EN INVENTARIO")
			return
		
	var cd = basic_attack_cd if skill_id == "basic_attack" else cooldowns.get(skill_id, 0.0)
	if cd <= 0:
		var r_val = 600.0 # Default
		var filters = {}
		var s_name = skill_id # Fallback para armas base (laser, missile, mine)
		var s_type = type
		
		if skill_id == "basic_attack":
			var b_cfg: Dictionary = get_basic_style_cfg()
			if not bool(b_cfg.get("enabled", true)):
				return
			r_val = float(b_cfg.get("range", 500.0))
			s_type = 0
			s_name = str(b_cfg.get("name", "Ataque Básico"))
			var b_payload = {
				"id": "basic_attack",
				"type": s_type,
				"range": r_val,
				"filters": {},
				"skill_name": s_name,
				"basicCategory": str(b_cfg.get("category", "ranged")),
				"arcDeg": float(b_cfg.get("arcDeg", 120.0)),
				"lineWidth": float(b_cfg.get("lineWidth", 32.0))
			}
			_skill_controller.start_aiming(b_payload)
			return
		elif skill_id.begins_with("sphere_"):
			var s_idx = int(skill_id.replace("sphere_", ""))
			var sm = get_node_or_null("SpheresManager")
			if sm:
				var sph = sm.get_equipped_skill(s_idx)
				if sph:
					s_name = sph.get("skill_name")
					if s_name == null: s_name = ""
					if s_name.to_upper().strip_edges() == "REFLECT":
						s_name = "REFLECT-OMEGA"
					if s_name != "" and (GameConstants.SKILLS_DATA.has(s_name) or GameConstants.SKILLS_DATA.has("REFLECT-OMEGA")):
						var s_data = GameConstants.SKILLS_DATA.get(s_name, GameConstants.SKILLS_DATA.get("REFLECT-OMEGA", {}))
						var raw_r = s_data.get("range")
						if raw_r != null and (raw_r is int or raw_r is float or raw_r is String):
							r_val = float(raw_r)
						else:
							r_val = 500.0 if s_name in ["BALIZA DE CURACION", "RESURRECCIÓN", "REFLECT-OMEGA", "ESCUDO CELULAR"] else 0.0
						filters = s_data.get("targetFilters", {})
						
						# v266.60: Auto-detección de tipo si no se especificó (o es -1)
						# aimType de AdminDash (-1=auto, 0=dir, 1=punto, 2=area, 3=instant) tiene prioridad
						if s_type == -1 and s_data.has("aimType"):
							var aim_override = int(s_data.get("aimType", -1))
							if aim_override >= 0:
								s_type = aim_override
						if s_type == -1:
							s_type = 3 # Instant por defecto
							if s_name in ["ESFERA DE TERROR", "BARRERA DE VIENTO", "BLINK"]:
								s_type = 0 # Apuntable (Directional)
							elif s_name in ["RESURRECCIÓN", "BALIZA DE CURACION", "REGENERACIÓN ALFA"]:
								s_type = 2 # Area
							elif s_name in ["PROVOCACION", "SMOKE-BOMB", "STEALTH", "FROST-TRAIL", "INVULNERABILIDAD", "HYPER-DASH", "TURBO-IMPULSO", "DIMENSIÓN EXTRAÑA"]:
								s_type = 3 # Instant
							elif s_name in ["REFLECT-OMEGA", "REFLECT", "ESCUDO CELULAR", "AUTO-REPARACIÓN", "NANO-REGENERACIÓN", "VÍNCULO VITAL"] or s_data.get("canTargetOthers", false):
								if s_data.get("canTargetOthers", false):
									s_type = 1 # PointClick (apuntado a objetivo como Escudo Celular)
								else:
									s_type = 3 # Instant (auto-uso en uno mismo)
							elif s_data.get("range", 0) > 0:
								s_type = 0 # Directional
		elif skill_id == "ultimate":
			s_name = equipped_ultimate
			var u_cfg = {}
			if NetworkManager and NetworkManager.server_config and NetworkManager.server_config.has("skillsData"):
				u_cfg = NetworkManager.server_config.get("skillsData", {}).get(equipped_ultimate, {})
			if typeof(u_cfg) != TYPE_DICTIONARY or u_cfg.is_empty():
				u_cfg = GameConstants.SKILLS_DATA.get(equipped_ultimate, {}) if GameConstants and "SKILLS_DATA" in GameConstants else {}
			if typeof(u_cfg) == TYPE_DICTIONARY:
				var raw_ur = u_cfg.get("range")
				if raw_ur != null and (raw_ur is int or raw_ur is float or raw_ur is String):
					r_val = float(raw_ur)
				else:
					r_val = 0.0
				filters = u_cfg.get("targetFilters", {})
				if s_type == -1 and u_cfg.has("aimType"):
					var u_aim_override = int(u_cfg.get("aimType", -1))
					if u_aim_override >= 0:
						s_type = u_aim_override
			if s_type == -1:
				s_type = 3 # INSTANT por defecto para Definitivas
		elif s_type == -1:
			s_type = 0 # Laser/Missile/Mine son Directional
			var t_idx = selected_ammo.get(skill_id, 0)
			var ammo_list = GameConstants.SHOP_ITEMS.ammo.get(skill_id, [])
			var ammo_entry = {}
			if t_idx < ammo_list.size():
				ammo_entry = ammo_list[t_idx]
				r_val = float(ammo_entry.get("range", 600.0))
			
			# Sincronizar bono dinámico de talentos de rango para que el indicador coincida exactamente con _shoot_skill
			var ts = get_tree().get_first_node_in_group("talent_system")
			var dyn_bonuses: Dictionary = ts.get_dynamic_bonuses() if is_instance_valid(ts) else {}
			var r_bonus_key = "ammo:" + skill_id + ":range"
			if dyn_bonuses.has(r_bonus_key):
				var r_mod = dyn_bonuses[r_bonus_key]
				if r_mod.get("flat", false):
					r_val += float(r_mod.get("val", 0.0))
				else:
					r_val *= (1.0 + float(r_mod.get("val", 0.0)))
		
		# Auto-target self logic
		if Input.is_action_pressed("auto_target_self") and (skill_id.begins_with("sphere_") or skill_id == "ultimate"):
			_on_skill_executed({
				"skill_id": skill_id,
				"angle": 0.0,
				"target": self,
				"pos": global_position
			})
			return
		
		var aim_payload = {"id": skill_id, "type": s_type, "range": r_val, "filters": filters, "skill_name": s_name}
		if s_type == 0 and selected_ammo.has(skill_id):
			var a_list = GameConstants.SHOP_ITEMS.ammo.get(skill_id, [])
			var idx = selected_ammo.get(skill_id, 0)
			if idx < a_list.size() and a_list[idx].has("explosionRadius"):
				aim_payload["explosionRadius"] = a_list[idx].get("explosionRadius")
		_skill_controller.start_aiming(aim_payload)

func _on_skill_executed(p_data: Dictionary):
	var id = p_data.skill_id
	if id in ["laser", "missile", "mine", "melee", "heal", "siphon", "emp", "electron"]:
		_shoot_skill(id, p_data.angle, p_data.get("pos", Vector2.ZERO))
	elif id.begins_with("sphere_"):
		var s_idx = int(id.replace("sphere_", ""))
		_use_sphere_skill(s_idx, p_data) # v260.91: Integración con lógica de esferas y targeting
	elif id == "ultimate":
		_execute_ultimate(p_data)
	elif id == "basic_attack":
		var b_angle: Variant = null if bool(p_data.get("is_mobile_tap", false)) else p_data.get("angle", null)
		var b_target: Node2D = p_data.get("target") as Node2D if (p_data.get("target") is Node2D) else null
		trigger_basic_attack(b_angle, b_target)

func get_combat_lock_delay_ms() -> float:
	var pilot_cfg: Dictionary = {}
	if NetworkManager and typeof(NetworkManager.server_config) == TYPE_DICTIONARY:
		var pc: Variant = NetworkManager.server_config.get("pilotConfig", {})
		if typeof(pc) == TYPE_DICTIONARY:
			pilot_cfg = pc as Dictionary
	if _is_safe_zone():
		return maxf(0.0, float(pilot_cfg.get("combatLockSafeZoneMs", 10000.0)))
	return maxf(0.0, float(pilot_cfg.get("combatLockOtherZonesMs", 60000.0)))

func is_in_combat() -> bool:
	var lock_ms: float = get_combat_lock_delay_ms()
	if lock_ms > 0.0 and last_combat_time > 0.0 and (Time.get_ticks_msec() - last_combat_time) < lock_ms:
		return true
	# Sincronía visual de Party: si algún compañero de party visible está en combate, consideramos combate activo
	if PartyManager and PartyManager.current_party and PartyManager.current_party.has("members"):
		var p_members = PartyManager.current_party.get("members", [])
		if p_members.size() > 1:
			for ent in get_tree().get_nodes_in_group("entities"):
				if is_instance_valid(ent) and ent != self and ent.has_method("is_in_combat"):
					var raw_id = ent.get("db_id")
					var ent_db_id = str(raw_id) if raw_id != null else ""
					if ent_db_id != "" and ent_db_id in p_members:
						if global_position.distance_to(ent.global_position) <= 2000.0:
							if ent.is_in_combat():
								return true
	return false

func _use_heal_skill(p_target):
	if p_target:
		# Enviar al servidor...
		NetworkManager.send_event("playerHeal", {"targetId": p_target.entity_id, "amount": 500})


var cooldowns = {
	"laser": 0.0, "missile": 0.0, "mine": 0.0,
	"melee": 0.0, "heal": 0.0, "siphon": 0.0, "emp": 0.0, "electron": 0.0,
	"sphere_0": 0.0, "sphere_1": 0.0, "sphere_2": 0.0, "sphere_3": 0.0
}
func _handle_cooldowns(p_delta):
	for s in cooldowns:
		if cooldowns[s] > 0: cooldowns[s] -= p_delta
	if basic_attack_cd > 0.0:
		basic_attack_cd = maxf(0.0, basic_attack_cd - p_delta)
	if (basic_combo_step > 0 or basic_finisher_ready) and basic_combo_expires_at_ms > 0 and Time.get_ticks_msec() >= basic_combo_expires_at_ms:
		basic_combo_step = 0
		basic_finisher_ready = false
		basic_combo_expires_at_ms = 0

# ==== CASTEO HELPERS ====
func _apply_cast_reduction(base_ms: float, dyn_key: String) -> float:
	if base_ms <= 0.0:
		return 0.0
	var red_pct: float = 0.0
	var ts = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts):
		if ts.has_method("get_bonuses"):
			red_pct += abs(float(ts.get_bonuses().get("cast_time_reduction", 0.0)))
		if dyn_key != "" and ts.has_method("get_dynamic_bonuses"):
			var d = ts.get_dynamic_bonuses().get(dyn_key, null)
			if d:
				red_pct += abs(float(d.get("val", 0.0)))
	if ultimate_passive_active and equipped_ultimate != "" and NetworkManager and NetworkManager.server_config:
		var u_cfg = NetworkManager.server_config.get("skillsData", {}).get(equipped_ultimate, {})
		if typeof(u_cfg) == TYPE_DICTIONARY:
			var ps = u_cfg.get("passive", {}).get("stats", {})
			if typeof(ps) == TYPE_DICTIONARY:
				red_pct += abs(float(ps.get("castTimeReductionPct", 0.0))) / 100.0
	var mult = maxf(0.1, 1.0 - red_pct)
	var out_ms = roundf(base_ms * mult)
	var ult_c = debuffs.get("ult_cast", null)
	if typeof(ult_c) == TYPE_DICTIONARY and float(ult_c.get("time_left", 0.0)) > 0.0:
		out_ms = roundf(out_ms * 0.6)
	return maxf(25.0, out_ms)

func _get_ammo_cast_ms(p_type: String, p_tier: int) -> float:
	if GameConstants.SHOP_ITEMS and GameConstants.SHOP_ITEMS.has("ammo"):
		var ammo_cfg = GameConstants.SHOP_ITEMS["ammo"].get(p_type, [])
		if p_tier >= 0 and p_tier < ammo_cfg.size():
			var base_ms = float(ammo_cfg[p_tier].get("castTimeMs", ammo_cfg[p_tier].get("castTime", 0)))
			return _apply_cast_reduction(base_ms, "ammo:" + p_type + ":castTimeMs")
	return 0.0

func _get_skill_cast_ms(skill_name: String) -> float:
	if skill_name == "":
		return 0.0
	var key = skill_name.to_upper().strip_edges().replace("Ó","O").replace("É","E").replace("Í","I").replace("Á","A").replace("Ú","U")
	var cfg = {}
	# Priorizar NetworkManager.server_config (siempre actualizado tras guardar en AdminDash)
	if NetworkManager and typeof(NetworkManager.server_config) == TYPE_DICTIONARY:
		var live_sd = NetworkManager.server_config.get("skillsData", {})
		if typeof(live_sd) == TYPE_DICTIONARY:
			if live_sd.has(skill_name):
				cfg = live_sd[skill_name]
			elif live_sd.has(key):
				cfg = live_sd[key]
	if (typeof(cfg) != TYPE_DICTIONARY or cfg.is_empty()) and GameConstants and "SKILLS_DATA" in GameConstants:
		if GameConstants.SKILLS_DATA.has(skill_name):
			cfg = GameConstants.SKILLS_DATA[skill_name]
		elif GameConstants.SKILLS_DATA.has(key):
			cfg = GameConstants.SKILLS_DATA[key]
	if typeof(cfg) == TYPE_DICTIONARY and not cfg.is_empty():
		var base_ms = float(cfg.get("castTimeMs", 0))
		var sk_id = str(cfg.get("id", ""))
		var dyn_k = ("skill:" + sk_id + ":castTimeMs") if sk_id != "" else ""
		return _apply_cast_reduction(base_ms, dyn_k)
	return 0.0

func _get_cast_color(p_type: String, p_detail: String) -> Color:
	if p_type == "ammo":
		var ammo_type = p_detail.to_lower()
		match ammo_type:
			"laser": return Color(0.95, 0.15, 0.15)      # Rojo fuerte
			"missile": return Color(1.0, 0.45, 0.0)      # Naranja brillante
			"mine": return Color(0.95, 0.75, 0.0)       # Amarillo/Naranja
			"melee": return Color(0.85, 0.25, 0.0)      # Rojo oscuro / Fuego
			"heal": return Color(0.15, 0.95, 0.15)       # Verde curación
			"siphon": return Color(0.85, 0.0, 0.85)      # Fucsia/Vampírico
			"emp": return Color(0.0, 0.75, 1.0)         # Celeste/Azul eléctrico
			"electron": return Color(1.0, 0.9, 0.0)     # Amarillo eléctrico
			_: return Color.WHITE
	elif p_type == "skill" or p_type == "ultimate":
		var skill_name = p_detail.to_upper().strip_edges().replace("Ó","O").replace("É","E").replace("Í","I").replace("Á","A").replace("Ú","U")
		if GameConstants.SKILLS_DATA.has(skill_name):
			var s_data = GameConstants.SKILLS_DATA[skill_name]
			var raw_type = str(s_data.get("type", "ataque")).to_lower()
			if "ataque" in raw_type:
				return Color(0.9, 0.35, 0.3)
			elif "defensa" in raw_type:
				return Color(0.3, 0.65, 0.9)
			elif "curacion" in raw_type or "curación" in raw_type:
				return Color(0.35, 0.85, 0.4)
			elif "utilidad" in raw_type or "movimiento" in raw_type:
				return Color(0.95, 0.9, 0.35)
		if GameConstants.SKILLS_DATA.has(p_detail):
			var s_data = GameConstants.SKILLS_DATA[p_detail]
			var raw_type = str(s_data.get("type", "ataque")).to_lower()
			if "ataque" in raw_type:
				return Color(0.9, 0.35, 0.3)
			elif "defensa" in raw_type:
				return Color(0.3, 0.65, 0.9)
			elif "curacion" in raw_type or "curación" in raw_type:
				return Color(0.35, 0.85, 0.4)
			elif "utilidad" in raw_type or "movimiento" in raw_type:
				return Color(0.95, 0.9, 0.35)
	elif p_type == "basic":
		var b_cfg: Dictionary = get_basic_style_cfg()
		var b_col: String = str(b_cfg.get("color", "#00e5ff"))
		if b_col != "" and Color.html_is_valid(b_col):
			return Color(b_col)
		return Color.CYAN
	return Color.WHITE

func _start_cast(p_duration_ms: float, p_type: String, p_angle: float, p_payload: Dictionary) -> bool:
	if is_casting:
		return false
	if p_duration_ms <= 0:
		return false
	# SILENCIO: bloquea municiones/skills, pero permite básicos si está configurado.
	if is_silenced and p_type != "basic":
		return false
	is_casting = true
	cast_duration = float(p_duration_ms) / 1000.0
	cast_elapsed = 0.0
	cast_type = p_type
	cast_payload = p_payload.duplicate(true)
	cast_angle = p_angle
	cast_start_pos = global_position
	# Congelar nave completamente
	is_moving = false
	autopilot_enabled = false
	target_position = global_position
	velocity = Vector2.ZERO
	joystick_direction = Vector2.ZERO
	rotation = p_angle
	if NetworkManager and NetworkManager.has_method("send_event"):
		var pos_v = p_payload.get("pos", Vector2.ZERO)
		if typeof(pos_v) != TYPE_VECTOR2:
			pos_v = Vector2.ZERO
		if p_type == "ammo":
			var tier = int(selected_ammo.get(p_payload.get("type","laser"), 0))
			NetworkManager.send_event("playerCastStart", {"ammoType": p_payload.get("type","laser"), "ammoTier": tier, "angle": p_angle, "x": global_position.x, "y": global_position.y, "targetId": p_payload.get("targetId", null), "posX": pos_v.x, "posY": pos_v.y})
		elif p_type == "basic":
			NetworkManager.send_event("playerCastStart", {"type": "basic", "styleId": p_payload.get("styleId", equipped_basic_style), "angle": p_angle, "x": global_position.x, "y": global_position.y, "targetId": p_payload.get("targetId", "")})
		else:
			NetworkManager.send_event("playerCastStart", {"skillName": p_payload.get("skillName",""), "sphereIdx": p_payload.get("sphereIdx", -1), "angle": p_angle, "x": global_position.x, "y": global_position.y, "targetId": p_payload.get("targetId", null), "posX": pos_v.x, "posY": pos_v.y})
	_force_move_sync()
	
	var detail = ""
	if p_type == "ammo":
		detail = p_payload.get("type", "laser")
	elif p_type == "basic":
		detail = str(p_payload.get("styleId", equipped_basic_style))
	else:
		detail = p_payload.get("skillName", "")
		
	_ensure_cast_visual(p_type, detail)
	_update_cast_visual(0.0)
	return true

func _update_cast(p_delta: float) -> bool:
	if not is_casting:
		return false
	# Cancelar si entra stun/fear/poly/dead
	if is_stunned or is_feared or (is_polymorphed and not poly_can_move) or is_dead:
		_cancel_cast("cc")
		return true
	cast_elapsed += p_delta
	# Mantener congelada y apuntando
	rotation = lerp_angle(rotation, cast_angle, 0.35)
	is_moving = false
	autopilot_enabled = false
	velocity = Vector2.ZERO
	target_position = cast_start_pos
	global_position = cast_start_pos
	var prog = clamp(cast_elapsed / max(0.01, cast_duration), 0.0, 1.0)
	_update_cast_visual(prog)
	if cast_elapsed >= cast_duration:
		_execute_cast()
		return true
	return true

func _execute_cast():
	_clear_cast_visual()
	var payload = cast_payload.duplicate(true)
	var was_type = cast_type
	var was_angle = cast_angle
	is_casting = false
	cast_duration = 0.0
	cast_elapsed = 0.0
	cast_type = ""
	cast_payload = {}
	cast_angle = 0.0
	if was_type == "ammo":
		_do_shoot_immediate(payload.get("type","laser"), was_angle, payload.get("pos", Vector2.ZERO), payload.get("targetId", null))
	elif was_type == "skill":
		var sid = int(payload.get("sphereIdx", -1))
		var pdata = {"angle": was_angle, "pos": payload.get("pos", global_position), "target": payload.get("target", null)}
		_do_sphere_skill_immediate(sid, pdata)
	elif was_type == "ultimate":
		if NetworkManager:
			var upos = payload.get("pos", global_position)
			NetworkManager.send_event("playerUseUltimate", {
				"skillName": str(payload.get("skillName", equipped_ultimate)),
				"angle": was_angle,
				"x": upos.x if typeof(upos) == TYPE_VECTOR2 else global_position.x,
				"y": upos.y if typeof(upos) == TYPE_VECTOR2 else global_position.y
			})
	elif was_type == "basic":
		_execute_basic_attack_immediate(was_angle, str(payload.get("targetId", "")), bool(payload.get("wasMoving", false)))
	
	# Procesar el buffer de casteo de forma diferida para evitar conflictos del frame actual
	call_deferred("_check_and_process_cast_buffer")

func _cancel_cast(reason: String = "manual"):
	if not is_casting:
		return
	_clear_cast_visual()
	_buffered_cast_action = {} # Limpiar el buffer ante interrupciones
	is_casting = false
	cast_duration = 0.0
	cast_elapsed = 0.0
	cast_type = ""
	cast_payload = {}
	cast_angle = 0.0
	if NetworkManager and NetworkManager.has_method("send_event"):
		NetworkManager.send_event("playerCastCancel", {"reason": reason})
	# feedback leve
	if reason == "manual":
		pass

func _check_and_process_cast_buffer():
	if _buffered_cast_action.is_empty():
		return
		
	var now = Time.get_ticks_msec()
	var elapsed = now - _buffered_cast_time
	if elapsed > CAST_BUFFER_WINDOW_MS:
		print("[BUFFER] Acción encolada expiró: ", elapsed, "ms")
		_buffered_cast_action = {}
		return
		
	var action = _buffered_cast_action.duplicate(true)
	_buffered_cast_action = {} # Limpiar para evitar recursiones
	
	print("[BUFFER] Procesando acción encolada del buffer...")
	if action.action_type == "ammo":
		_shoot_skill(action.ammo_type, action.angle, action.pos)
	elif action.action_type == "skill":
		_use_sphere_skill(action.sphere_id, action.payload)
	elif action.action_type == "ultimate":
		_execute_ultimate(action.payload)

func is_currently_casting() -> bool:
	return is_casting

func _get_hud_base_y() -> float:
	var base_y = -40.0
	if is_in_group("player"):
		base_y = -35.0
	elif entity_type >= 101:
		base_y = -180.0
		
	var is_projected = get_meta("is_single_world", false) and is_instance_valid(world_root_3d)
	if is_projected:
		base_y = 0.0
	return base_y

func _ensure_cast_visual(p_type: String, p_detail: String):
	_current_cast_color = _get_cast_color(p_type, p_detail)
	_ensure_cast_visual_2d(p_type, p_detail)
	_ensure_cast_visual_3d(p_type, p_detail)

func _ensure_cast_visual_3d(p_type: String, p_detail: String):
	if is_instance_valid(_cast_visual_3d):
		_cast_visual_3d.queue_free()
		_cast_visual_3d = null
	if p_type != "skill":
		return
	var norm_detail: String = p_detail.to_upper().strip_edges().replace("Ó", "O").replace("É", "E").replace("Í", "I").replace("Á", "A").replace("Ú", "U")
	if norm_detail != "PROVOCACION":
		return
	if not is_instance_valid(world_root_3d):
		return
	var charge_scene: PackedScene = load("res://VFX/scenes/VFX_Provocacion_Charge.tscn") as PackedScene
	if not charge_scene:
		return
	var inst: Node = charge_scene.instantiate()
	if inst is Node3D:
		var charge_node: Node3D = inst as Node3D
		charge_node.position = Vector3.ZERO
		world_root_3d.add_child(charge_node)
		_cast_visual_3d = charge_node
		if _cast_visual_3d.has_method("play_charge"):
			_cast_visual_3d.call("play_charge")
		if _cast_visual_3d.has_method("set_charge_progress"):
			_cast_visual_3d.call("set_charge_progress", 0.0)

func _ensure_cast_visual_2d(_p_type: String, _p_detail: String):
	if is_instance_valid(_cast_visual_2d):
		return
	var ui = get("_ui_wrapper")
	if not is_instance_valid(ui):
		ui = get_node_or_null("HUD_Layer_Final")
	if not is_instance_valid(ui):
		return
		
	var base_y = _get_hud_base_y()
	
	var container = Control.new()
	container.name = "CastBar2D"
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Ancho 44 (mismo de la barra de vida), alto 2 (mitad de 4)
	container.custom_minimum_size = Vector2(44, 2)
	container.size = Vector2(44, 2)
	# Centrado en X (-22) y posicionado debajo de la barra de vida (base_y + 2.0)
	container.position = Vector2(-22, base_y + 2.0)
	container.z_index = 10
	
	var bg = ColorRect.new()
	bg.name = "BG"
	bg.color = Color(0.08, 0.08, 0.1, 0.75)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.add_child(bg)
	
	var fg = ColorRect.new()
	fg.name = "FG"
	fg.color = _current_cast_color
	fg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fg.anchor_right = 0
	fg.offset_left = 0
	fg.offset_right = 0
	fg.offset_top = 0
	fg.offset_bottom = 0
	container.add_child(fg)
	
	ui.add_child(container)
	_cast_visual_2d = container

func _update_cast_visual(progress: float):
	progress = clamp(progress, 0.0, 1.0)
	if is_instance_valid(_cast_visual_2d):
		var fg = _cast_visual_2d.get_node_or_null("FG")
		if is_instance_valid(fg):
			fg.anchor_right = progress
			fg.color = _current_cast_color
	if is_instance_valid(_cast_visual_3d) and _cast_visual_3d.has_method("set_charge_progress"):
		_cast_visual_3d.call("set_charge_progress", progress)

func _clear_cast_visual():
	if is_instance_valid(_cast_visual_2d):
		_cast_visual_2d.queue_free()
		_cast_visual_2d = null
	if is_instance_valid(_cast_visual_3d):
		_cast_visual_3d.queue_free()
		_cast_visual_3d = null

func _start_remote_cast_visual(duration_ms: float, angle: float, p_type: String, p_detail: String):
	_remote_cast_active = true
	_remote_cast_duration = max(0.01, float(duration_ms)/1000.0)
	_remote_cast_elapsed = 0.0
	_remote_cast_angle = angle
	rotation = angle
	_ensure_cast_visual(p_type, p_detail)
	_update_cast_visual(0.0)

func _clear_remote_cast_visual():
	_remote_cast_active = false
	_remote_cast_duration = 0.0
	_remote_cast_elapsed = 0.0
	_clear_cast_visual()

func _on_remote_cast_started(data: Dictionary):
	var sid = str(data.get("id",""))
	if sid != str(entity_id):
		return
	var dur = float(data.get("duration", 0))
	var ang = float(data.get("angle", rotation))
	var c_type = str(data.get("type", "ammo"))
	var detail = ""
	if c_type == "ammo":
		detail = str(data.get("ammoType", "laser"))
	else:
		detail = str(data.get("skillName", ""))
	_start_remote_cast_visual(dur, ang, c_type, detail)

func _on_remote_cast_cancelled(data: Dictionary):
	var sid = str(data.get("id",""))
	if sid != str(entity_id):
		return
	_clear_remote_cast_visual()



func _on_inventory_received(p_data):
	var gd = p_data
	if typeof(p_data) == TYPE_DICTIONARY and p_data.has("player"):
		gd = p_data["player"]
		
	if typeof(gd) == TYPE_DICTIONARY:
		# v236.15: Extraer gameData si viene anidado (común en login_success)
		if gd.has("gameData"): gd = gd["gameData"]
		
		if gd.has("items"): 
			inventory = gd["items"]
		elif gd.has("inventory"): 
			inventory = gd["inventory"]
		if gd.has("equipped"): equipped = gd["equipped"]
		if gd.has("extraSlots") and typeof(gd["extraSlots"]) == TYPE_DICTIONARY:
			extra_slots = gd["extraSlots"].duplicate()
		if gd.has("hubs"): hubs = int(gd["hubs"])
		if gd.has("ohcu"): ohculianos = int(gd["ohcu"])
		if gd.has("level"): level = int(gd["level"])
		if gd.has("exp"): current_exp = float(gd["exp"])
		if gd.has("equippedUltimate"):
			equipped_ultimate = str(gd["equippedUltimate"])
			_refresh_ultimate_passive_local()
		if gd.has("basicAttack") and typeof(gd["basicAttack"]) == TYPE_DICTIONARY:
			_apply_basic_attack_dict(gd["basicAttack"])

		
		# v300.81: Los talentos ahora se sincronizan SOLO a través del TalentSystem.gd
		# Evitamos duplicidad de datos en Player.gd
		
		# v240.95: Sincronía de Munición en Tiempo Real (Fix Shop Update)
		if gd.has("ammo") and typeof(gd["ammo"]) == TYPE_DICTIONARY:
			ammo = gd["ammo"].duplicate()
		if gd.has("selectedAmmo") and typeof(gd["selectedAmmo"]) == TYPE_DICTIONARY:
			selected_ammo = gd["selectedAmmo"].duplicate()
		
		# v235.95: Persistencia de Esferas Orbitales
		if gd.has("spheres"):
			var sm = get_node_or_null("SpheresManager")
			if sm:
				var sph_data = gd["spheres"]
				_suppress_sphere_validation = true
				for i in range(min(sph_data.size(), 4)):
					# v760.0: Sincronizar slot completo (esfera instalada + skill equipada)
					sm.equip_item(i, sph_data[i])
				_suppress_sphere_validation = false
				_validate_skill_slot_requirements()
				_validate_ammo_slot_requirements()

	
	_recalculate_stats()

func _recalculate_stats():
	if not GameConstants or not GameConstants.is_loaded or not (GameConstants.SHIP_MODELS is Array) or GameConstants.SHIP_MODELS.is_empty():
		return

	var total_sh_bonus = 0.0
	var total_hp_bonus = 0.0
	var speed_bonus = 0.0
	var hp_mod_flat = 0.0
	var hp_mod_pct = 0.0
	var speed_mod_flat = 0.0
	var speed_mod_pct = 0.0
	var shield_mod_flat = 0.0
	var shield_mod_pct = 0.0
	var dmg_mod_flat = 0.0
	var dmg_mod_pct = 0.0
	
	var ship_base = GameConstants.get_ship_by_id(current_ship_id)
	if ship_base.is_empty():
		return
			
	var base_dmg_val = float(ship_base.get("baseDmg", ship_base.get("base_damage", 0.0)))
	base_laser_damage = base_dmg_val

	var talent_system = get_tree().get_first_node_in_group("talent_system")
	var bonuses: Dictionary = talent_system.get_bonuses() if is_instance_valid(talent_system) else {}
	var dynamic_bonuses: Dictionary = talent_system.get_dynamic_bonuses() if is_instance_valid(talent_system) else {}

	var shield_equip_mult = maxf(0.1, 1.0 + float(bonuses.get("shield_equip_pct", 0.0)))
	var engine_equip_mult = maxf(0.1, 1.0 + float(bonuses.get("engine_equip_pct", 0.0)))
	var sphere_stats_mult = maxf(0.1, 1.0 + float(bonuses.get("sphere_stats_pct", 0.0)))
	var ult_passive_mult = maxf(0.1, 1.0 + float(bonuses.get("ult_passive_pct", 0.0)))
	var weapon_talent_bonus = float(bonuses.get("weapon_equip_pct", 0.0))

	for cat in equipped:
		var slot_list = equipped[cat]
		if typeof(slot_list) != TYPE_ARRAY: continue
		for item in slot_list:
			if typeof(item) != TYPE_DICTIONARY: continue
			var type = str(item.get("type", cat)).to_lower()
			var bonus = float(item.get("base", 0))
			if type == "w" or type == "laser" or cat == "w":
				base_laser_damage += bonus
				var wid = str(item.get("id", ""))
				if wid != "" and dynamic_bonuses.has("weapon:" + wid + ":base"):
					weapon_talent_bonus += float(dynamic_bonuses["weapon:" + wid + ":base"].get("val", 0.0))
				var sv = float(item.get("speedMod", 0))
				if item.get("speedModType", "percent") == "flat": speed_mod_flat += sv
				else: speed_mod_pct += sv
				var hv = float(item.get("hpMod", 0))
				if item.get("hpModType", "percent") == "flat": hp_mod_flat += hv
				else: hp_mod_pct += hv
				var shv_w = float(item.get("shieldMod", 0))
				if item.get("shieldModType", "percent") == "flat": shield_mod_flat += shv_w
				else: shield_mod_pct += shv_w
				var dv_w = float(item.get("dmgMod", 0))
				if dv_w != 0.0:
					if item.get("dmgModType", "percent") == "flat": dmg_mod_flat += dv_w
					else: dmg_mod_pct += dv_w
			elif type == "s" or type == "shield" or cat == "s":
				total_sh_bonus += bonus * shield_equip_mult
				var hv = float(item.get("hpMod", 0))
				if item.get("hpModType", "percent") == "flat": hp_mod_flat += hv * shield_equip_mult
				else: hp_mod_pct += hv * shield_equip_mult
				var shv_s = float(item.get("shieldMod", 0))
				if item.get("shieldModType", "percent") == "flat": shield_mod_flat += shv_s * shield_equip_mult
				else: shield_mod_pct += shv_s * shield_equip_mult
				var sv = float(item.get("speedMod", 0))
				if item.get("speedModType", "percent") == "flat": speed_mod_flat += sv * shield_equip_mult
				else: speed_mod_pct += sv * shield_equip_mult
				var dv_s = float(item.get("dmgMod", 0))
				if dv_s != 0.0:
					if item.get("dmgModType", "percent") == "flat": dmg_mod_flat += dv_s
					else: dmg_mod_pct += dv_s
			elif type == "e" or type == "engine" or cat == "e":
				speed_bonus += bonus * engine_equip_mult
				var shv = float(item.get("shieldMod", 0))
				if item.get("shieldModType", "percent") == "flat": shield_mod_flat += shv * engine_equip_mult
				else: shield_mod_pct += shv * engine_equip_mult
				var hv = float(item.get("hpMod", 0))
				if item.get("hpModType", "percent") == "flat": hp_mod_flat += hv * engine_equip_mult
				else: hp_mod_pct += hv * engine_equip_mult
				var sv_e = float(item.get("speedMod", 0))
				if item.get("speedModType", "percent") == "flat": speed_mod_flat += sv_e * engine_equip_mult
				else: speed_mod_pct += sv_e * engine_equip_mult
				var dv_e = float(item.get("dmgMod", 0))
				if dv_e != 0.0:
					if item.get("dmgModType", "percent") == "flat": dmg_mod_flat += dv_e
					else: dmg_mod_pct += dv_e
			elif type == "h" or type == "hp" or type == "x" or cat == "h" or cat == "x":
				total_hp_bonus += bonus
	
	vision_range = float(ship_base.get("vision", 1300.0))

	# Bonificaciones de Esferas equipadas (paridad con statCalculator.js y EstadisticasTab)
	var sphere_mods = Entity.get_equipped_sphere_bonuses(self)
	total_hp_bonus += float(sphere_mods.get("hp_flat", 0.0)) * sphere_stats_mult
	total_sh_bonus += float(sphere_mods.get("shield_flat", 0.0)) * sphere_stats_mult
	speed_bonus += float(sphere_mods.get("speed_flat", 0.0)) * sphere_stats_mult
	hp_mod_pct += float(sphere_mods.get("hp_pct", 0.0)) * sphere_stats_mult
	shield_mod_pct += float(sphere_mods.get("shield_pct", 0.0)) * sphere_stats_mult
	speed_mod_pct += float(sphere_mods.get("speed_pct", 0.0)) * sphere_stats_mult
	var sphere_dmg_pct = (float(sphere_mods.get("dmg_pct", 0.0)) / 100.0) * sphere_stats_mult
			
	var base_hp_val = float(ship_base.get("hp", 0.0)) + total_hp_bonus + hp_mod_flat
	var base_sh_val = float(ship_base.get("shield", 0.0)) + total_sh_bonus + shield_mod_flat
	var base_speed_val = float(ship_base.get("speed", 0.0)) + speed_bonus + speed_mod_flat
	
	var ult_passive_dmg_pct = 0.0
	if ultimate_passive_active and equipped_ultimate != "" and NetworkManager and NetworkManager.server_config:
		var u_cfg = NetworkManager.server_config.get("skillsData", {}).get(equipped_ultimate, {})
		if typeof(u_cfg) == TYPE_DICTIONARY:
			var ps = u_cfg.get("passive", {}).get("stats", {})
			if typeof(ps) == TYPE_DICTIONARY:
				hp_mod_pct += float(ps.get("hpPct", 0.0)) * ult_passive_mult
				shield_mod_pct += float(ps.get("shieldPct", 0.0)) * ult_passive_mult
				speed_mod_pct += float(ps.get("speedPct", 0.0)) * ult_passive_mult
				ult_passive_dmg_pct = (float(ps.get("dmgPct", 0.0)) / 100.0) * ult_passive_mult

	var hp_mod_mult = maxf(0.1, 1.0 + hp_mod_pct / 100.0)
	var speed_mod_mult = maxf(0.2, 1.0 + speed_mod_pct / 100.0)
	var shield_mod_mult = maxf(0.1, 1.0 + shield_mod_pct / 100.0)
	var dmg_mod_mult = 1.0 + dmg_mod_pct / 100.0
	
	if is_instance_valid(talent_system):
		max_hp = round(base_hp_val * maxf(0.15, 1.0 + float(bonuses.get("hp_pct", 0.0))) * hp_mod_mult)
		max_shield = round(base_sh_val * maxf(0.15, 1.0 + float(bonuses.get("sh_pct", 0.0))) * shield_mod_mult)
		var battery_pct = clampf(float(bonuses.get("keystone_battery_pct", 0.0)), 0.0, 0.8)
		if battery_pct > 0.0:
			var converted = round(max_hp * battery_pct)
			max_hp = maxf(100.0, max_hp - converted)
			max_shield += round(converted * 1.5)
		speed = round(base_speed_val * maxf(0.3, 1.0 + float(bonuses.get("speed_pct", 0.0))) * speed_mod_mult)
		base_laser_damage = (base_laser_damage * (1.0 + float(bonuses.get("dmg_pct", 0.0)) + float(bonuses.get("laser_dmg_pct", 0.0)) + weapon_talent_bonus + sphere_dmg_pct + ult_passive_dmg_pct) * dmg_mod_mult) + dmg_mod_flat
		# Bonuses adicionales de talentos (desde valores base para evitar crecimiento exponencial)
		hp_regen = 5.0 * (1.0 + float(bonuses.get("hp_regen", 0.0)))
		sh_regen = 15.0 * (1.0 + float(bonuses.get("shield_regen", 0.0)))
	else:
		max_hp = round(base_hp_val * hp_mod_mult)
		max_shield = round(base_sh_val * shield_mod_mult)
		speed = round(base_speed_val * speed_mod_mult)
		base_laser_damage = (base_laser_damage * (1.0 + sphere_dmg_pct + ult_passive_dmg_pct) * dmg_mod_mult) + dmg_mod_flat
		hp_regen = 5.0
		sh_regen = 15.0
	
	if electron_speed_buff_timer > 0.0:
		speed = round(speed * (1.0 + (electron_speed_buff_pct * electron_speed_buff_stacks) / 100.0))
	if ult_speed_buff_timer > 0.0 and ult_speed_buff_pct > 0.0:
		speed = round(speed * (1.0 + ult_speed_buff_pct / 100.0))
	_base_calculated_speed = speed
	if _temp_speed_bonus > 0.0:
		speed += _temp_speed_bonus
	
	save_progress()
	_update_tags()
	_emit_stats()
	if is_instance_valid(_ui_wrapper):
		_ui_wrapper.queue_redraw()
	_update_hud_offsets()

func _apply_temp_speed_delta(prev_bonus: float, new_bonus: float):
	if _base_calculated_speed > 0.0:
		speed = _base_calculated_speed + new_bonus
	else:
		speed = maxf(10.0, speed - prev_bonus + new_bonus)

func take_damage(amt: float, attacker_pos: Vector2 = Vector2.ZERO, attacker_id: String = "", ammo_type: String = ""):
	if is_in_strange_dimension or in_strange_dimension:
		return
	if amt <= 0.0:
		return
	super.take_damage(amt, attacker_pos, attacker_id, ammo_type)
	apply_shake(amt * 0.15) # v260: Shake leve
	# v240.69: Eliminado envío duplicado al servidor. Projectile.gd ya se encarga de notificar 
	# el daño exacto con el enemyType correcto. Hacerlo aquí duplicaba el daño (1 hit = 2 hits) 
	# y enviaba eventos "fantasma" que reiniciaban contadores de combate.

func _is_safe_zone() -> bool:
	return GameConstants.is_safe_zone(current_zone)

func _notify_safe_zone_block():
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("notify"):
		hud.notify("ZONA SEGURA: El combate está deshabilitado en este sector", "warn")

# v420: Cartel + log cuando un slot bloqueado/vacío intenta usarse
func _notify_skill_block(msg: String):
	print("[PLAYER] ", msg)
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("notify"):
		hud.notify(msg, "warn")

func _ammo_display_name(ammo_type: String) -> String:
	match ammo_type:
		"laser": return "LÁSER"
		"missile": return "MISIL"
		"mine": return "MINA"
	return ammo_type.to_upper()

func _shoot_skill(p_type: String, p_angle: float, p_target_pos: Vector2 = Vector2.ZERO):
	if cooldowns.get(p_type, 0.0) > 0.0:
		return
	if is_casting:
		_buffered_cast_action = {
			"action_type": "ammo",
			"ammo_type": p_type,
			"angle": p_angle,
			"pos": p_target_pos
		}
		_buffered_cast_time = Time.get_ticks_msec()
		print("[BUFFER] Munición encolada en el buffer: ", p_type)
		return
	# Zona segura (Lobby): defensa en profundidad, nunca disparar
	if _is_safe_zone():
		return
	var t_idx_cast = selected_ammo.get(p_type, 0)
	var cast_ms_ammo = _get_ammo_cast_ms(p_type, t_idx_cast)
	if cast_ms_ammo > 0:
		var payload = {"type": p_type, "angle": p_angle, "pos": p_target_pos, "targetId": null}
		if _start_cast(cast_ms_ammo, "ammo", p_angle, payload):
			return
	_do_shoot_immediate(p_type, p_angle, p_target_pos, null)

func _do_shoot_immediate(p_type: String, p_angle: float, p_target_pos: Vector2 = Vector2.ZERO, _p_target_id = null):
	if cooldowns.get(p_type, 0.0) > 0.0:
		return
	if _is_safe_zone():
		return
	last_combat_time = Time.get_ticks_msec()
	if NetworkManager:
		NetworkManager.send_event("playerHitByEnemy", { "damage": 0, "id": entity_id, "attackerType": "combat_ping" })
	
	var t_idx = selected_ammo.get(p_type, 0)
	var current_ammo = 0
	if ammo.has(p_type) and t_idx < ammo[p_type].size():
		current_ammo = ammo[p_type][t_idx]
	
	if current_ammo <= 0: return

	# Munición permanente como ítem (sin descuento por cantidad)
	_emit_stats()
	# v900.0: sonido de munición (ammo sound + fallback)
	if AudioManager and AudioManager.has_method("play_sfx_path"):
		var ammo_sfx_path = ""
		var ammo_vol = 0.0
		var ammo_maxd = 1000.0
		if GameConstants.SHOP_ITEMS and GameConstants.SHOP_ITEMS.has("ammo"):
			var ammo_cfg = GameConstants.SHOP_ITEMS["ammo"].get(p_type, [])
			if t_idx < ammo_cfg.size():
				ammo_sfx_path = str(ammo_cfg[t_idx].get("sound", ""))
				var ammo_pct = float(ammo_cfg[t_idx].get("soundVolumePercent", ammo_cfg[t_idx].get("soundVolume", 100.0)))
				ammo_vol = linear_to_db(clamp(ammo_pct / 100.0, 0.0001, 1.0))
				ammo_maxd = float(ammo_cfg[t_idx].get("soundMaxDist", 1000.0))
		if not ammo_sfx_path.is_empty():
			AudioManager.play_sfx_path(ammo_sfx_path, global_position, ammo_vol, ammo_maxd, "Combat", 1.0, 0.05, 55, "ammo_local_" + p_type, 3)
		# Si no hay sonido configurado (AdminDash -> sound vacío) silencio intencional, sin fallback ni warning
	
	is_moving = false
	autopilot_enabled = false
	target_position = global_position
	rotation = p_angle 

	var ammo_mult = 1.0
	var mult_list = GameConstants.AMMO_MULTIPLIERS.get(p_type, [1.0])
	if t_idx < mult_list.size(): ammo_mult = mult_list[t_idx]
	
	var r_val = 600.0
	var ammo_list = GameConstants.SHOP_ITEMS.ammo.get(p_type, [])
	var item_data = {}
	if t_idx < ammo_list.size():
		r_val = ammo_list[t_idx].get("range", 600.0)
		item_data = ammo_list[t_idx]
	
	# v400.70: Obtener el cooldown del Admin Dash (en ms) con fallback a 1.0s
	var cd_ms = float(item_data.get("cooldown", 1000.0))

	# v901.0: Bonificaciones dinámicas de talentos por munición (Rango, Velocidad, Daño, Cooldown)
	var ts = get_tree().get_first_node_in_group("talent_system")
	var dyn_bonuses: Dictionary = ts.get_dynamic_bonuses() if is_instance_valid(ts) else {}

	# 1. Rango / Alcance
	var r_bonus_key = "ammo:" + p_type + ":range"
	if dyn_bonuses.has(r_bonus_key):
		var r_mod = dyn_bonuses[r_bonus_key]
		if r_mod.get("flat", false):
			r_val += float(r_mod.get("val", 0.0))
		else:
			r_val *= (1.0 + float(r_mod.get("val", 0.0)))

	# 2. Velocidad de Proyectil
	var spd_val = float(item_data.get("bulletSpeed", 800.0))
	var spd_bonus_key = "ammo:" + p_type + ":bulletSpeed"
	if dyn_bonuses.has(spd_bonus_key):
		var s_mod = dyn_bonuses[spd_bonus_key]
		if s_mod.get("flat", false):
			spd_val += float(s_mod.get("val", 0.0))
		else:
			spd_val *= (1.0 + float(s_mod.get("val", 0.0)))

	# 3. Cooldown
	var cd_red_pct: float = 0.0
	var cd_bonus_key = "ammo:" + p_type + ":cooldown"
	if dyn_bonuses.has(cd_bonus_key):
		cd_red_pct += abs(float(dyn_bonuses[cd_bonus_key].get("val", 0.0)))
	if is_instance_valid(ts) and ts.has_method("get_bonuses"):
		cd_red_pct += abs(float(ts.get_bonuses().get("fire_rate_pct", 0.0)))
	if ultimate_passive_active and equipped_ultimate != "" and NetworkManager and NetworkManager.server_config:
		var u_cd_cfg = NetworkManager.server_config.get("skillsData", {}).get(equipped_ultimate, {})
		if typeof(u_cd_cfg) == TYPE_DICTIONARY:
			var u_ps = u_cd_cfg.get("passive", {}).get("stats", {})
			if typeof(u_ps) == TYPE_DICTIONARY:
				cd_red_pct += abs(float(u_ps.get("fireRatePct", 0.0))) / 100.0
	if cd_red_pct > 0.0:
		cd_ms = max(50.0, cd_ms * maxf(0.1, 1.0 - cd_red_pct))
	cooldowns[p_type] = float(cd_ms) / 1000.0
	
	# v260.95: Lógica de Minas y Bombas Electron de Precisión (Despliegue hacia cursor)
	if (p_type == "electron" or p_type == "mine") and p_target_pos != Vector2.ZERO:
		var dist = global_position.distance_to(p_target_pos)
		r_val = min(r_val, dist)

	var final_damage = base_laser_damage * ammo_mult
	var dmg_bonus_key = "ammo:" + p_type + ":damage"
	if dyn_bonuses.has(dmg_bonus_key):
		var d_mod = dyn_bonuses[dmg_bonus_key]
		if d_mod.get("flat", false):
			final_damage += float(d_mod.get("val", 0.0))
		else:
			final_damage *= (1.0 + float(d_mod.get("val", 0.0)))
	if final_damage > 0.0:
		final_damage = maxf(1.0, roundf(final_damage))

	var ult_debuff = debuffs.get("ult_dmg", null)
	var has_ult_dmg = typeof(ult_debuff) == TYPE_DICTIONARY and float(ult_debuff.get("time_left", 0.0)) > 0.0
	var ult_dmg_mult = (1.0 + ult_damage_buff_pct / 100.0) if (has_ult_dmg and ult_damage_buff_pct > 0.0) else 1.0
	var final_payload = {
		"id": entity_id, "x": global_position.x, "y": global_position.y,
		"angle": p_angle, "rotation": rotation, "type": p_type, "ammoType": t_idx, 
		"senderId": entity_id, "damageBoost": final_damage, "ultDmgMult": ult_dmg_mult, "range": r_val,
		"bulletSpeed": spd_val
	}
	
	# Copiar propiedades adicionales del tier (ej. explosionRadius) al payload
	for key in item_data:
		if not final_payload.has(key):
			final_payload[key] = item_data[key]
			
	shoot_fired.emit(final_payload)
	NetworkManager.send_event("playerFire", final_payload)
	# apply_shake(1.2) # v260: Shake muy leve al disparar (removido por pedido del usuario)
	_force_move_sync()

func _use_sphere_skill(id: int, p_data: Dictionary):
	if is_casting:
		_buffered_cast_action = {
			"action_type": "skill",
			"sphere_id": id,
			"payload": p_data.duplicate(true)
		}
		_buffered_cast_time = Time.get_ticks_msec()
		print("[BUFFER] Habilidad encolada en el buffer: sphere_", id)
		return
	var key = "sphere_" + str(id)
	if cooldowns[key] > 0: return
	# CASTEO HABILIDAD
	var skill_for_cast = null
	var sm_for_cast = get_node_or_null("SpheresManager")
	if is_instance_valid(sm_for_cast):
		skill_for_cast = sm_for_cast.get_equipped_skill(id)
	if skill_for_cast:
		var s_name_cast = skill_for_cast.skill_name if "skill_name" in skill_for_cast else str(skill_for_cast.get("skill_name",""))
		var cast_ms_skill = _get_skill_cast_ms(s_name_cast)
		if cast_ms_skill > 0:
			var payload_s = {"skillName": s_name_cast, "sphereIdx": id, "angle": p_data.get("angle", rotation), "pos": p_data.get("pos", global_position), "target": p_data.get("target", null), "targetId": null}
			if is_instance_valid(p_data.get("target")):
				var tg = p_data.get("target")
				if "entity_id" in tg: payload_s["targetId"] = tg.entity_id
				elif tg.has_method("get_id"): payload_s["targetId"] = tg.get_id()
			if _start_cast(cast_ms_skill, "skill", p_data.get("angle", rotation), payload_s):
				return
	_do_sphere_skill_immediate(id, p_data)

func _do_sphere_skill_immediate(id: int, p_data: Dictionary):
	var key = "sphere_" + str(id)
	if cooldowns[key] > 0: return
	var sm = get_node_or_null("SpheresManager")
	if not is_instance_valid(sm): return

	# Zona segura (Lobby): defensa en profundidad, nunca usar habilidades
	if _is_safe_zone():
		return
	
	var skill = sm.get_equipped_skill(id)
	if not skill: return
	
	if skill.skill_name == "BLINK" and p_data.has("pos"):
		set_meta("_last_blink_target", p_data.pos)
	
	# v5.1: Objetivo explícito (Fix Auto-Self en modo PC)
	var final_target = p_data.get("target")
	
	var target_id = null
	if is_instance_valid(final_target):
		if "entity_id" in final_target: target_id = final_target.entity_id
		elif final_target.has_method("get_id"): target_id = final_target.get_id()
		else: target_id = str(final_target.name)
		
	var is_targeted = false
	var skill_range = 0.0
	var s_data = {}
	
	if GameConstants.SKILLS_DATA.has(skill.skill_name):
		s_data = GameConstants.SKILLS_DATA[skill.skill_name]
		is_targeted = s_data.get("canTargetOthers", false)
		skill_range = s_data.get("range", 0.0)
		
	if is_targeted and target_id == null:
		if skill.skill_name == "VÍNCULO VITAL":
			return
		else:
			final_target = self
			target_id = entity_id
		
	# v4.8: Validación de rango en cliente
	if is_targeted and target_id != entity_id and skill_range > 0:
		var target_node = final_target
		if is_instance_valid(target_node):
			var dist = global_position.distance_to(target_node.global_position)
			if dist > skill_range + 5.0:
				if has_method("_spawn_damage_text"):
					_spawn_damage_text("¡Objetivo fuera de rango!", Color.RED)
				print("[SKILL] Cancelado: Objetivo fuera de rango.")
				return
		
	# v4.2: Evitar autodaño/autocura si el objetivo es otro
	var is_self = (target_id == null or target_id == entity_id)

	# BLOQUEO PREVENTIVO LOCAL: VÍNCULO VITAL no permite auto-casteo
	if skill.skill_name == "VÍNCULO VITAL" and is_self:
		if has_method("_spawn_damage_text"):
			_spawn_damage_text("¡No puedes enlazarte a ti mismo!", Color.RED)
		print("[SKILL] Cancelado localmente: Vínculo Vital no permite auto-casteo.")
		return
	
	if is_self and skill.skill_name != "REGENERACIÓN ALFA" and skill.skill_name != "BALIZA DE CURACION":
		# Auto-lanzamiento: Activar efectos locales inmediatos
		if not sm.use_skill(id): return
	else:
		# Lanzamiento a otros o habilidades de area física: NO activar localmente
		pass
		
	# Enviar al servidor para que procese y broadcastee a todos
	NetworkManager.send_event("playerSphereSkill", {
		"id": id, "skillName": skill.skill_name, "powerValue": skill.power_value,
		"targetId": target_id, "posX": p_data.pos.x, "posY": p_data.pos.y,
		"angle": p_data.get("angle", rotation)
	})
	# v900.0: sonido de habilidad local (2D con maxDist)
	if AudioManager and AudioManager.has_method("play_skill_sound"):
		AudioManager.play_skill_sound(skill.skill_name, global_position)
	
	# Cooldown persistente basado en la configuración en milisegundos (ms)
	var cd_val = 5.0
	if GameConstants.SKILLS_DATA.has(skill.skill_name):
		var cd_ms = GameConstants.SKILLS_DATA[skill.skill_name].get("cd", 5000.0)
		cd_val = float(cd_ms) / 1000.0
	elif "cooldown" in skill:
		cd_val = skill.cooldown
	cooldowns[key] = cd_val

func set_joystick_direction(dir: Vector2):
	if is_casting and dir != Vector2.ZERO:
		_cancel_cast("manual")
		return
	joystick_direction = dir
	if dir != Vector2.ZERO:
		is_moving = false
		autopilot_enabled = false

func get_effective_move_speed() -> int:
	if is_dead or is_stunned or is_rooted or (is_polymorphed and not poly_can_move):
		return 0
	var slow_val = (speed * (slow_points / 100.0)) if slow_is_percentage else slow_points
	return roundi(maxf(10.0, speed - slow_val - _freeze_slow_val))

func _apply_movement():
	if is_casting:
		velocity = Vector2.ZERO
		return
	var slow_val = (speed * (slow_points / 100.0)) if slow_is_percentage else slow_points
	var final_speed = max(10.0, speed - slow_val - _freeze_slow_val) # v268.40

	if is_feared:
		rotation = lerp_angle(rotation, fear_vector.angle(), 0.25)
		velocity = fear_vector * final_speed
	elif joystick_direction != Vector2.ZERO:
		var move_dir = joystick_direction
		var map_node = get_tree().get_first_node_in_group("map")
		if is_instance_valid(map_node) and map_node.has_method("get_camera_oriented_direction"):
			move_dir = map_node.get_camera_oriented_direction(joystick_direction)
		var target_angle = move_dir.angle()
		rotation = lerp_angle(rotation, target_angle, 0.25)
		var dir = Vector2.RIGHT.rotated(rotation)
		velocity = dir * final_speed
	elif is_moving:
		var dist = global_position.distance_to(target_position)
		var threshold = 15.0
		if get_node_or_null("/root/SettingsManager"):
			threshold = 15.0 / max(0.1, SettingsManager.click_sensitivity)
			
		if dist > threshold:
			var target_angle = (target_position - global_position).angle()
			rotation = lerp_angle(rotation, target_angle, 0.25)
			var dir = Vector2.RIGHT.rotated(rotation)
			velocity = dir * final_speed
		else:
			is_moving = false
			autopilot_enabled = false
			velocity = Vector2.ZERO
	else:
		velocity = Vector2.ZERO

	# v901.2: Atracción constante y continua de Bolas de Fuego
	var em = get_parent().get_node_or_null("EntityManager") if is_instance_valid(get_parent()) else null
	if not is_instance_valid(em):
		em = get_node_or_null("/root/MainGame/EntityManager")
	if is_instance_valid(em) and em.has_method("get_active_fireball_pull_vector"):
		var fb_pull: Vector2 = em.get_active_fireball_pull_vector(global_position)
		if fb_pull != Vector2.ZERO:
			velocity += fb_pull

	# Feedback Visual
	if is_polymorphed:
		modulate = Color(0.7, 0.95, 1.0, 1.0)
	elif is_stunned or is_feared:
		var target_color = Color(1.5, 1.5, 3.5, 1.0)
		target_color.a = modulate.a
		modulate = modulate.lerp(target_color, 0.15)
	elif poison_timer > 0.0 or debuffs.has("poison") or status_effects.get("poisoned", false):
		var target_color = Color(0.55, 1.10, 0.55, 1.0) # Verdecito
		target_color.a = modulate.a
		modulate = modulate.lerp(target_color, 0.15)
	elif bleed_timer > 0.0 or debuffs.has("bleed") or status_effects.get("bleeding", false):
		var target_color = Color(1.15, 0.55, 0.55, 1.0) # Rojito
		target_color.a = modulate.a
		modulate = modulate.lerp(target_color, 0.15)
	elif slow_points > 1.0 or slow_timer > 0.0 or debuffs.has("slow") or status_effects.get("slowed", false):
		var target_color = Color(0.55, 0.85, 1.15, 1.0) # Celestito
		target_color.a = modulate.a
		modulate = modulate.lerp(target_color, 0.15)
	elif not _is_currently_invisible and not _is_currently_camouflaged:
		var target_color = Color.WHITE
		target_color.a = modulate.a
		modulate = modulate.lerp(target_color, 0.15)

	if velocity != Vector2.ZERO:
		_prevent_terrain_mountain_crossing()
		
	if velocity != Vector2.ZERO:
		if move_and_slide():
			for i in get_slide_collision_count():
				var col = get_slide_collision(i)
				var obj = col.get_collider()
				if obj and (obj.is_in_group("enemies") or obj.is_in_group("remote_players")):
					global_position += col.get_normal() * 2.0
					velocity = velocity.bounce(col.get_normal()) * 0.5
	elif is_moving:
		# Si intentaba moverse por click o autopilot hacia una montaña infranqueable, detener
		is_moving = false
		autopilot_enabled = false

		# v531.0: Nebulosa FANTASMA — clamp DESACTIVADO. Solo visual para referencia de pixeles del AdminDash.
		# El jugador puede atravesar libremente la nebulosa sin choque. Si quieres reactivar el choque duro, descomenta:
		# var w_size = GameConstants.GAME_CONFIG.get("worldSize", 4000)
		# var h_size = w_size
		# var p_node = get_parent()
		# if is_instance_valid(p_node) and "current_map_node" in p_node and is_instance_valid(p_node.current_map_node):
		# 	var mn = p_node.current_map_node
		# 	w_size = mn.world_size
		# 	if "map_height" in mn and mn.map_height > 0.0:
		# 		h_size = mn.map_height
		# global_position.x = clamp(global_position.x, 10, w_size - 10)
		# global_position.y = clamp(global_position.y, 10, h_size - 10)
		pass

## v1000.5: Bloqueo de avance contra elevaciones del Terrain3D en tiempo real (muro infranqueable)
## Mantiene el vuelo plano original del juego mientras impide atravesar montañas
func _prevent_terrain_mountain_crossing(delta: float = -1.0) -> void:
	var map_node = null
	var p_node = get_parent()
	if is_instance_valid(p_node) and "current_map_node" in p_node and is_instance_valid(p_node.current_map_node):
		map_node = p_node.current_map_node
	else:
		map_node = get_tree().get_first_node_in_group("map")
		
	if not is_instance_valid(map_node) or not map_node.has_method("get_terrain_height_at_pos"):
		return
		
	# Lectura dinámica del umbral sin alturas fijas hardcodeadas (0.8m: base del relieve para evitar que la nave se incruste)
	var threshold = 0.8
	if "terrain_collision_height_threshold" in map_node and map_node.terrain_collision_height_threshold > 0.0:
		threshold = float(map_node.terrain_collision_height_threshold)
	elif "max_ship_terrain_height" in map_node and map_node.max_ship_terrain_height > 0.0:
		threshold = float(map_node.max_ship_terrain_height)
	elif "terrain_height_threshold" in map_node and map_node.terrain_height_threshold > 0.0:
		threshold = float(map_node.terrain_height_threshold)
		
	if GameConstants and "GAME_CONFIG" in GameConstants and GameConstants.GAME_CONFIG is Dictionary:
		if GameConstants.GAME_CONFIG.has("terrainHeightThreshold"):
			threshold = float(GameConstants.GAME_CONFIG.terrainHeightThreshold)
		elif GameConstants.GAME_CONFIG.has("maxTerrainHeight"):
			threshold = float(GameConstants.GAME_CONFIG.maxTerrainHeight)
			
	var cur_h = map_node.get_terrain_height_at_pos(global_position)
	var step = 16.0
	var h_px = map_node.get_terrain_height_at_pos(global_position + Vector2(step, 0))
	var h_nx = map_node.get_terrain_height_at_pos(global_position + Vector2(-step, 0))
	var h_py = map_node.get_terrain_height_at_pos(global_position + Vector2(0, step))
	var h_ny = map_node.get_terrain_height_at_pos(global_position + Vector2(0, -step))
	var grad = Vector2(h_px - h_nx, h_py - h_ny) # Vector gradiente que apunta hacia la cima de la montaña
	
	# Si ya estamos en o sobre la cota de la montaña (por spawn o empujón), expulsar suavemente cuesta abajo
	if cur_h >= threshold:
		if grad.length_squared() > 0.0001:
			var downhill = -grad.normalized()
			global_position += downhill * 3.0
			if velocity.dot(-downhill) > 0.0:
				velocity = velocity.slide(-downhill)
		else:
			velocity = Vector2.ZERO
		return
		
	var speed_len = velocity.length()
	if speed_len <= 0.001:
		return
		
	var dt = delta if delta > 0.0 else get_physics_process_delta_time()
	var move_dir = velocity / speed_len
	var perp_dir = Vector2(-move_dir.y, move_dir.x)
	var probe_dist = max(34.0, speed_len * dt * 2.5)
	
	# Sondeo de 3 puntos frontales (centro, izquierda, derecha) con envergadura para que trompa y alas frenen a tiempo
	var p_center = global_position + move_dir * probe_dist
	var p_left = global_position + (move_dir * probe_dist) + (perp_dir * 18.0)
	var p_right = global_position + (move_dir * probe_dist) - (perp_dir * 18.0)
	
	var h_fc = map_node.get_terrain_height_at_pos(p_center)
	var h_fl = map_node.get_terrain_height_at_pos(p_left)
	var h_fr = map_node.get_terrain_height_at_pos(p_right)
	var max_forward_h = max(h_fc, max(h_fl, h_fr))
	
	if max_forward_h >= threshold:
		# La montaña bloquea el avance frontal: intentar deslizamiento tangencial (slide) a lo largo de la ladera
		if grad.length_squared() > 0.0001:
			var wall_normal = -grad.normalized() # Normal apuntando hacia el terreno plano
			var slide_vel = velocity.slide(wall_normal)
			if slide_vel.length_squared() > 1.0:
				var slide_target = global_position + slide_vel.normalized() * probe_dist
				if map_node.get_terrain_height_at_pos(slide_target) < threshold:
					velocity = slide_vel
					return
		# Deslizamiento ortogonal independiente (X e Y)
		if abs(velocity.x) > 0.1:
			var test_x = global_position + Vector2(sign(velocity.x), 0) * probe_dist
			if map_node.get_terrain_height_at_pos(test_x) < threshold:
				velocity.y = 0.0
				return
		if abs(velocity.y) > 0.1:
			var test_y = global_position + Vector2(0, sign(velocity.y)) * probe_dist
			if map_node.get_terrain_height_at_pos(test_y) < threshold:
				velocity.x = 0.0
				return
		velocity = Vector2.ZERO

func set_autopilot(p_dest: Vector2):
	if get_meta("spawn_locked", false):
		return # Bloquear piloto automático si la barrera de spawn está activa
	target_position = p_dest
	is_moving = true
	autopilot_enabled = true

func _sync_with_server(p_delta):
	sync_timer += p_delta
	if sync_timer >= SYNC_INTERVAL:
		sync_timer = 0.0
		if global_position.distance_to(last_sent_pos) > 1.0:
			_force_move_sync()

var last_sent_rotation = 0.0
func change_ammo(p_type: String, p_tier: int):
	if selected_ammo.has(p_type):
		selected_ammo[p_type] = p_tier
		_emit_stats()

func _force_move_sync():
	last_sent_pos = global_position
	last_sent_rotation = rotation
	NetworkManager.send_event("playerMovement", {
		"id": entity_id, "x": global_position.x, "y": global_position.y,
		"rotation": rotation, "hp": current_hp, "sh": current_shield,
		"maxHp": max_hp, "maxSh": max_shield, "maxShield": max_shield,
		"zone": current_zone 
	})

func respawn():
	is_dead = false
	slow_points = 0.0
	slow_is_percentage = false
	slow_timer = 0.0
	set_debuff_timer("slow", 0.0)
	ult_speed_buff_timer = 0.0
	ult_speed_buff_pct = 0.0
	set_debuff_timer("ult_speed", 0.0)
	_stop_sleep_aura()
	_stop_sleep_zzz()
	_recalculate_stats()
	current_hp = max_hp
	current_shield = max_shield
	if GameConstants.is_safe_zone(current_zone):
		global_position = Vector2(1000, 1000)
	else:
		global_position = Vector2(randf_range(1500, 2500), randf_range(1500, 2500))
	target_position = global_position
	visible = true; modulate.a = 1.0; show()
	set_physics_process(true); set_process(true)

	# v421.1: Reactivar formas de colisión 2D al revivir
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", false)

	_update_tags()
	NetworkManager.send_event("playerRespawn", {
		"id": entity_id, "hp": max_hp, "sh": max_shield,
		"x": global_position.x, "y": global_position.y, "zone": current_zone
	})

func _on_connection_lost_player():
	entity_id = ""
	is_dead = false
	_has_synced_stats = false
	current_hp = 0.0
	max_hp = 0.0
	current_shield = 0.0
	max_shield = 0.0
	_display_hp = 0.0
	_display_shield = 0.0
	base_laser_damage = 0.0
	velocity = Vector2.ZERO
	visible = false
	invalidate_map_cache()
	if is_instance_valid(world_root_3d):
		world_root_3d.queue_free()
		world_root_3d = null
	if is_instance_valid(_ui_wrapper):
		_ui_wrapper.visible = false

func _on_login_success(p_in):
	_is_initializing = true # v269.170: Silenciar save_progress redundante
	self.entity_id = str(p_in.get("socketId", ""))
	self.db_id = str(p_in.get("id", ""))
	self.username = p_in.get("username", p_in.get("user", "Piloto"))
	self.clan_tag = str(p_in.get("clanTag", "")) # v244.110
	
	# Cargar slots específicos del usuario ahora que sabemos su nombre
	load_ammo_slots_local()
	call_deferred("_sync_ammo_slots_to_server")
	
	# v263.030: Refrescar tags de todas las entidades al conocer nuestro propio clan
	if clan_tag != "":
		call_deferred("_refresh_all_entity_tags")
	
	if p_in.has("gameData"):
		var gd = p_in.gameData
		hubs = int(gd.get("hubs", 0))
		ohculianos = int(gd.get("ohcu", 0))
		inventory = gd.get("inventory", [])
		equipped = gd.get("equipped", equipped)
		ammo = gd.get("ammo", ammo)
		selected_ammo = gd.get("selected_ammo", selected_ammo)
		if gd.has("lastPos"):
			var lp = gd["lastPos"]
			global_position = Vector2(lp.get("x", 2000), lp.get("y", 2000))
			target_position = global_position
		# v210.190: Sincronización final de Visuales y Stats
		current_ship_id = int(gd.get("currentShipId", 1))
		current_zone = int(gd.get("zone", 1)) # v238.45: Recuperación de sector

		level = int(gd.get("level", 1))
		current_exp = float(gd.get("exp", 0))
		# Sincronía de puntos para UI base
		skill_points = int(gd.get("skillPoints", 0))
		
		# v221.26: Cargar estado PvP persistente de la cuenta
		if gd.has("pvpEnabled"):
			self.pvp_status = !!gd["pvpEnabled"]

		# v210.191: FORZAR REDRAW VISUAL (Fix: Asset Inconsistency)
		_setup_ship_visuals() 
		print("[CLIENT] Nave configurada ID: ", current_ship_id, " para ", username)
		
		# v690.2: Al entrar, quitar municiones equipadas que ya no cumplan requisitos
		call_deferred("_validate_ammo_slot_requirements")
		
		var sm = get_node_or_null("SpheresManager")
		if sm and gd.has("spheres"):
			var raw_spheres = gd["spheres"].duplicate()
			# v246.2: Delegar la hidratación al SpheresManager para evitar desincronizaciones de clases
			_suppress_sphere_validation = true
			for i in range(min(raw_spheres.size(), 4)):
				sm.equip_item(i, raw_spheres[i])
			_suppress_sphere_validation = false
			_validate_skill_slot_requirements()
			
			if sm.has_method("_update_visuals"):
				sm._update_visuals()

		if gd.has("equippedUltimate"):
			equipped_ultimate = str(gd.get("equippedUltimate", ""))
		elif p_in.has("equippedUltimate"):
			equipped_ultimate = str(p_in.get("equippedUltimate", ""))
		if gd.has("basicAttack") and typeof(gd["basicAttack"]) == TYPE_DICTIONARY:
			_apply_basic_attack_dict(gd["basicAttack"])
		if p_in.has("ultimatePassiveActive"):
			ultimate_passive_active = bool(p_in.get("ultimatePassiveActive", false))
		else:
			_refresh_ultimate_passive_local()
		call_deferred("_refresh_ultimate_passive_local")

		# Calcular primero maxHp/maxShield reales desde el servidor y autoload GameConstants antes de asignar HP/Shield
		_recalculate_stats()
		if p_in.has("maxHp") and float(p_in.get("maxHp", 0.0)) > 0.0:
			max_hp = float(p_in.get("maxHp"))
		if p_in.has("maxShield") and float(p_in.get("maxShield", 0.0)) >= 0.0:
			max_shield = float(p_in.get("maxShield"))

		current_hp = float(p_in.get("hp", gd.get("hp", max_hp)))
		current_shield = float(p_in.get("shield", gd.get("shield", max_shield)))
		# v_fix_dead: Guardia de seguridad — si venimos con hp=0 de la DB (legacy o bug), restaurar al loguear
		if current_hp <= 0.0 and max_hp > 0.0:
			current_hp = max_hp
			current_shield = max_shield
			print("[PLAYER] AVISO: HP restaurado al loguear (estaba en 0 en DB)")
		if max_hp > 0.0:
			current_hp = minf(current_hp, max_hp)
		if max_shield >= 0.0:
			current_shield = minf(current_shield, max_shield)
		_display_hp = current_hp
		_display_shield = current_shield
		_has_synced_stats = true
		
		# v221.35: Sincronía inicial con el HUD
		if is_instance_valid(get_parent()) and get_parent().has_node("HUD/MainHUD"):
			get_parent().get_node("HUD/MainHUD").set_pvp_status(pvp_status)
		
		update_stats({"pvpEnabled": pvp_status, "isInvulnerable": p_in.get("isInvulnerable", false)})
	_update_tags()
	_emit_stats()
	if is_instance_valid(_ui_wrapper):
		_ui_wrapper.queue_redraw()
	_update_hud_offsets()
	queue_redraw()
	_is_initializing = false # v269.170: Restaurar guardado normal

func _on_enemy_dead(_data): pass
func _on_reward_received(_data): pass

func _on_level_up(p_data: Dictionary):
	level = int(p_data.get("level", level + 1))
	_emit_stats()

func _emit_stats():
	stats_changed.emit({
		"hp": current_hp, "maxHp": max_hp,
		"sh": current_shield, "maxSh": max_shield,
		"hubs": hubs, "ohcu": ohculianos,
		"level": level, "current_exp": current_exp, "next_level_exp": next_level_exp
	})

func update_stats(data):
	# v221.40: Solo actualizar pvp_status si el servidor lo manda explícitamente
	if data.has("pvpEnabled"): 
		pvp_status = !!data.pvpEnabled
	# v410: La velocidad del jugador local la calcula _recalculate_stats(), no el servidor
	if data.has("speed") and not is_in_group("player"):
		speed = float(data.speed)
	if data.has("electronSpeedBuff"):
		var eb = data.electronSpeedBuff
		electron_speed_buff_timer = float(eb.get("duration", 0.0)) / 1000.0
		electron_speed_buff_pct = float(eb.get("pct", 15.0))
		electron_speed_buff_stacks = int(eb.get("stacks", 0))
		set_debuff_timer("electron_speed", electron_speed_buff_timer, electron_speed_buff_stacks)
		_recalculate_stats()
	if data.has("ultSpeedBuff"):
		var ub = data.ultSpeedBuff
		ult_speed_buff_timer = float(ub.get("duration", 0.0)) / 1000.0
		ult_speed_buff_pct = float(ub.get("pct", 0.0))
		set_debuff_timer("ult_speed", ult_speed_buff_timer)
		_recalculate_stats()
	if data.has("isSlowed") and not bool(data.isSlowed):
		slow_timer = 0.0
		slow_points = 0.0
		set_debuff_timer("slow", 0.0)
	_apply_synced_buffs(data)

	# Raíces: sync periódico. Solo afecta el movimiento.
	if data.has("root"):
		root_timer = float(data.root) / 1000.0
		is_rooted = root_timer > 0.0
		set_debuff_timer("root", root_timer)
		if not is_rooted:
			root_timer = 0.0

	# Silencio: sync periódico. Solo afecta skills/casteos.
	if data.has("silence"):
		silence_timer = float(data.silence) / 1000.0
		is_silenced = silence_timer > 0.0
		set_debuff_timer("silence", silence_timer)
		if not is_silenced:
			silence_timer = 0.0

	# v410: Polimorfia - Recibir flags de movimiento/habilidades del servidor
	var poly_active = false
	if data.has("isPolymorphed"):
		poly_active = bool(data.isPolymorphed)
	elif data.has("polymorphed"):
		poly_active = bool(data.polymorphed)
		
	if data.has("isPolymorphed") or data.has("polymorphed"):
		is_polymorphed = poly_active
		_poly_authoritative = poly_active  # v410.3: Sincronizar flag autoritativo base
		status_effects["polymorphed"] = poly_active
		
		if not poly_active:
			poly_timer = 0.0
			poly_can_move = true
			poly_can_use_skills = true
			if not _has_any_status_color():
				modulate = Color.WHITE
			_force_clear_poly_visual()  # Limpiar inmediatamente
		else:
			# Saneamiento de tipo de datos (soportar bool nativo y string de red)
			if data.has("polyCanMove"): 
				poly_can_move = str(data.polyCanMove) == "true" or data.polyCanMove == true
			if data.has("polyCanUseSkills"): 
				poly_can_use_skills = str(data.polyCanUseSkills) == "true" or data.polyCanUseSkills == true
			
			if data.has("polyDuration"):
				poly_timer = float(data.polyDuration) / 1000.0
			elif data.has("polyEndTime"):
				var now_unix_ms: float = float(NetworkManager.get_secure_server_time_ms()) if (NetworkManager and NetworkManager.has_method("get_secure_server_time_ms")) else (Time.get_unix_time_from_system() * 1000.0)
				poly_timer = max(0.0, (float(data.polyEndTime) - now_unix_ms) / 1000.0)
			elif poly_timer <= 0.0:
				poly_timer = 0.0  # v410.2: No reiniciar timer a 4.0; esperar a statusEffectsSync
	
	# v311.0: Conservar el target_position de click si el jugador se está moviendo y llega una actualización de posición del server.
	var old_target_pos = target_position
	
	# Guardar valores de HP y escudo antes de la actualización del servidor
	var old_hp = current_hp
	var old_shield = current_shield
	
	super.update_stats(data)
	
	# Calcular daño real recibido tras la sincronización del servidor
	var dmg_hp = old_hp - current_hp
	var dmg_sh = old_shield - current_shield
	var total_dmg = dmg_hp + dmg_sh
	
	# v380.0: Si el jugador recibe daño real de red, hacer temblar la cámara
	if total_dmg > 1.0:
		apply_shake(total_dmg * 0.15)
	
	if data.has("x") and data.has("y"):
		# No forzar correcciones que choquen con un arrastre legítimo del hook en curso (evitar titileo)
		if not has_meta("_active_pull_tween") or is_teleporting:
			global_position = Vector2(float(data.x), float(data.y))
			if is_moving:
				target_position = old_target_pos
			else:
				target_position = global_position
			
	_emit_stats()

func save_progress():
	# v269.170: Seguridad absoluta - No guardar si estamos cargando o el socket no está listo
	if _is_initializing or not NetworkManager or not NetworkManager.network_connected: return
	
	NetworkManager.send_event("saveProgress", {
		"hubs": hubs, "ohcu": ohculianos, "exp": current_exp,
		"level": level,
		# v300.82: ELIMINADO skillTree de aquí. El servidor es la única autoridad.
		"hp": current_hp, "shield": current_shield,
		"maxHp": max_hp, "maxShield": max_shield,
		"ownedShips": owned_ships, "currentShipId": current_ship_id,
		"lastPos": {"x": global_position.x, "y": global_position.y}
	})

func _find_skill_by_name(n: String):
	if n == "": return null
	var target_n = n.to_upper().strip_edges()
	
	var skill_paths = {
		"TURBO-IMPULSO": "res://scripts/resources/skills/Skill_TurboImpulse.gd",
		"ESCUDO CELULAR": "res://scripts/resources/skills/Skill_ShieldCell.gd",
		"AUTO-REPARACIÓN": "res://scripts/resources/skills/Skill_RepairKit.gd",
		"REFLECT-OMEGA": "res://scripts/resources/skills/Skill_Reflect.gd",
		"REFLECT": "res://scripts/resources/skills/Skill_Reflect.gd",
		"NANO-REGENERACIÓN": "res://scripts/resources/skills/Skill_RegenPath.gd",
		"HYPER-DASH": "res://scripts/resources/skills/Skill_HyperDash.gd",
		"INVULNERABILIDAD": "res://scripts/resources/skills/Skill_Invulnerability.gd",
		"BLINK": "res://scripts/resources/skills/Skill_Blink.gd",
		"SMOKE-BOMB": "res://scripts/resources/skills/Skill_SmokeBomb.gd",
		"STEALTH": "res://scripts/resources/skills/Skill_Stealth.gd",
		"REGENERACIÓN ALFA": "res://scripts/resources/skills/Skill_AlphaRegen.gd",
		"BARRERA DE VIENTO": "res://scripts/resources/skills/Skill_WindBarrier.gd",
		"VÍNCULO VITAL": "res://scripts/resources/skills/Skill_VitalLink.gd",
		"BALIZA DE CURACION": "res://scripts/resources/skills/Skill_HealBeacon.gd",
		"PROVOCACION": "res://scripts/resources/skills/Skill_Provocacion.gd",
		"RESURRECCIÓN": "res://scripts/resources/skills/Skill_Resurreccion.gd",
		"ESFERA DE TERROR": "res://scripts/resources/skills/Skill_FearSphere.gd",
		"HOOKSHOT": "res://scripts/resources/skills/Skill_Hookshot.gd"
	}
	
	if skill_paths.has(target_n):
		var script = load(skill_paths[target_n])
		if script:
			return script.new()
	return null


func apply_shake(amount: float):
	if get_node_or_null("/root/SettingsManager"):
		if not SettingsManager.camera_shake_enabled: return
		amount *= SettingsManager.camera_shake_intensity
		
	_shake_amount += amount
	_shake_amount = min(_shake_amount, 100.0)

func _update_shake(_delta):
	if _shake_amount > 0.1:
		if is_instance_valid(_cam_node):
			_cam_node.offset = Vector2(randf_range(-_shake_amount, _shake_amount), randf_range(-_shake_amount, _shake_amount))
		_shake_amount *= _shake_decay
	else:
		if is_instance_valid(_cam_node):
			_cam_node.offset = Vector2.ZERO
		_shake_amount = 0.0

# v263.030: Refrescar etiquetas de clan en todas las entidades remotas
func _refresh_all_entity_tags():
	for entity in get_tree().get_nodes_in_group("remote_players"):
		if is_instance_valid(entity) and entity.has_method("_update_tags"):
			entity._update_tags()

# ============================================================
# DEFINITIVA (SLOT 3): ACTIVA + PASIVA DE ESPECIALIZACIÓN
# ============================================================

func equip_ultimate(ult_name: String):
	if NetworkManager:
		NetworkManager.send_event("equipUltimate", {"ultName": ult_name})

func trigger_ultimate():
	trigger_skill_by_id("ultimate", -1)

func _execute_ultimate(p_data: Dictionary = {}):
	if is_dead or is_silenced:
		return
	if is_casting:
		_buffered_cast_action = {
			"action_type": "ultimate",
			"payload": p_data.duplicate(true)
		}
		_buffered_cast_time = Time.get_ticks_msec()
		return
	if equipped_ultimate == "":
		_notify_skill_block("SIN DEFINITIVA EQUIPADA EN SLOT 3")
		return
	if _is_safe_zone():
		_notify_safe_zone_block()
		return
	if float(cooldowns.get("ultimate", 0.0)) > 0.05:
		return
	var cast_ms: float = _get_skill_cast_ms(equipped_ultimate)
	var ult_angle = float(p_data.get("angle", rotation))
	var ult_pos = p_data.get("pos", global_position)
	if cast_ms > 0.0:
		_start_cast(cast_ms, "ultimate", ult_angle, {"skillName": equipped_ultimate, "pos": ult_pos})
	elif NetworkManager:
		NetworkManager.send_event("playerUseUltimate", {
			"skillName": equipped_ultimate,
			"angle": ult_angle,
			"x": ult_pos.x if typeof(ult_pos) == TYPE_VECTOR2 else global_position.x,
			"y": ult_pos.y if typeof(ult_pos) == TYPE_VECTOR2 else global_position.y
		})

func _on_ultimate_updated(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	if data.has("equippedUltimate"):
		equipped_ultimate = str(data.get("equippedUltimate", ""))
	if data.has("ultimatePassiveActive"):
		ultimate_passive_active = bool(data.get("ultimatePassiveActive", false))

func _on_ultimate_triggered(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var cd_ms = float(data.get("cdMs", 30000.0))
	cooldowns["ultimate"] = cd_ms / 1000.0

func _on_ultimate_cd_refund(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var pct: float = clampf(float(data.get("cdResetPct", 100.0)) / 100.0, 0.0, 1.0)
	var is_full: bool = pct >= 0.999
	var inc_spheres: bool = bool(data.get("includeSpheres", true))
	var inc_ammo: bool = bool(data.get("includeAmmo", true))
	var inc_basic: bool = bool(data.get("includeBasic", true))

	if inc_spheres:
		for i in range(4):
			var key = "sphere_" + str(i)
			if cooldowns.has(key) and float(cooldowns[key]) > 0.0:
				cooldowns[key] = 0.0 if is_full else float(cooldowns[key]) * (1.0 - pct)

	if inc_ammo:
		for k in cooldowns.keys():
			var ks := str(k)
			if ks == "ultimate" or ks.begins_with("sphere_"):
				continue
			if float(cooldowns[k]) > 0.0:
				cooldowns[k] = 0.0 if is_full else float(cooldowns[k]) * (1.0 - pct)

	if inc_basic and basic_attack_cd > 0.0:
		basic_attack_cd = 0.0 if is_full else basic_attack_cd * (1.0 - pct)

func _validate_ultimate_slot_requirements():
	if _suppress_sphere_validation or _is_initializing or equipped_ultimate == "":
		return
	if not NetworkManager or not NetworkManager.server_config:
		return
	if not NetworkManager.get("quests_state_loaded"):
		return
	var skills = NetworkManager.server_config.get("skillsData", {})
	var cfg = skills.get(equipped_ultimate, {})
	if typeof(cfg) != TYPE_DICTIONARY or not bool(cfg.get("isUltimate", false)):
		equipped_ultimate = ""
		ultimate_passive_active = false
		equip_ultimate("")
		return
	var reqs = cfg.get("requirements", [])
	if typeof(reqs) == TYPE_ARRAY and not reqs.is_empty() and NetworkManager.has_method("check_requirements_local"):
		var r = NetworkManager.check_requirements_local(reqs)
		if not bool(r.get("ok", true)):
			var u_name = str(cfg.get("name", equipped_ultimate))
			equipped_ultimate = ""
			ultimate_passive_active = false
			equip_ultimate("")
			NetworkManager.game_notification.emit({
				"msg": "⚠️ DEFINITIVA DESEQUIPADA (" + u_name + "): " + str(r.get("msg", "requisitos no cumplidos")),
				"type": "warning"
			})

func _refresh_ultimate_passive_local():
	if equipped_ultimate == "" or not NetworkManager or not NetworkManager.server_config:
		ultimate_passive_active = false
		return
	var skills = NetworkManager.server_config.get("skillsData", {})
	var cfg = skills.get(equipped_ultimate, {})
	if typeof(cfg) != TYPE_DICTIONARY or not bool(cfg.get("isUltimate", false)):
		ultimate_passive_active = false
		return
	var reqs = cfg.get("requirements", [])
	if typeof(reqs) == TYPE_ARRAY and not reqs.is_empty() and NetworkManager.has_method("check_requirements_local"):
		var r1 = NetworkManager.check_requirements_local(reqs)
		if not r1.get("ok", true):
			ultimate_passive_active = false
			return
	var passive = cfg.get("passive", {})
	var p_reqs = passive.get("requirements", []) if typeof(passive) == TYPE_DICTIONARY else []
	if typeof(p_reqs) == TYPE_ARRAY and not p_reqs.is_empty() and NetworkManager.has_method("check_requirements_local"):
		var r2 = NetworkManager.check_requirements_local(p_reqs)
		ultimate_passive_active = bool(r2.get("ok", false))
	else:
		ultimate_passive_active = true

func _on_combo_cooldown_refund(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var refund_sec = maxf(0.0, float(data.get("refundMs", 0.0)) / 1000.0)
	if refund_sec <= 0.0:
		return
	var inc_spheres: bool = bool(data.get("includeSpheres", true))
	var inc_ult: bool = bool(data.get("includeUltimate", false))
	var inc_ammo: bool = bool(data.get("includeAmmo", false))
	if inc_spheres:
		for i in range(4):
			var key = "sphere_" + str(i)
			if cooldowns.has(key) and float(cooldowns[key]) > 0.0:
				cooldowns[key] = maxf(0.0, float(cooldowns[key]) - refund_sec)
	if inc_ult and cooldowns.has("ultimate") and float(cooldowns["ultimate"]) > 0.0:
		cooldowns["ultimate"] = maxf(0.0, float(cooldowns["ultimate"]) - refund_sec)
	if inc_ammo:
		for a_type in ammo_slots:
			var a_key: String = str(a_type)
			if cooldowns.has(a_key) and float(cooldowns[a_key]) > 0.0:
				cooldowns[a_key] = maxf(0.0, float(cooldowns[a_key]) - refund_sec)

func _on_combo_charges_sync(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var pools = data.get("pools", [])
	if typeof(pools) != TYPE_ARRAY:
		pools = []
	var updated_charges: Dictionary = {}
	for pool in pools:
		if typeof(pool) != TYPE_DICTIONARY:
			continue
		var pid = str(pool.get("id", ""))
		if pid == "":
			continue
		var col_str = str(pool.get("color", "#ffe066"))
		var col = Color(col_str) if Color.html_is_valid(col_str) else Color("#ffe066")
		var time_left = maxf(0.0, float(pool.get("durationMs", 0.0)) / 1000.0)
		var total_sec = maxf(time_left, float(pool.get("totalMs", 0.0)) / 1000.0)
		updated_charges[pid] = {
			"id": pid,
			"name": str(pool.get("name", pid)),
			"icon": str(pool.get("icon", "⚡")),
			"color": col,
			"stacks": int(pool.get("stacks", 1)),
			"max_stacks": max(1, int(pool.get("maxStacks", 5))),
			"min_ready": max(1, int(pool.get("minReadyStacks", 1))),
			"is_ready": bool(pool.get("isReady", false)),
			"is_max": bool(pool.get("isMax", false)),
			"time_left": time_left,
			"total": maxf(0.5, total_sec)
		}
	active_combo_charges = updated_charges

	# Limpiar cargas viejas si existieran en la barra StatusEffects (ahora viven encima de los slots detonadores)
	for existing_key in debuffs.keys():
		if str(existing_key).begins_with("charge_"):
			set_debuff_timer(existing_key, 0.0)
			dynamic_buff_meta.erase(existing_key)

func _on_combo_ready(data):
	if has_method("_spawn_damage_text"):
		var col = Color("#c77dff")
		var act_key = ""
		var pool_icon = "⚡"
		var stacks := 0
		var is_max := false
		if typeof(data) == TYPE_DICTIONARY:
			if data.has("color") and Color.html_is_valid(str(data.get("color", ""))):
				col = Color(str(data.get("color")))
			act_key = str(data.get("actionKey", ""))
			if data.has("poolIcon") and str(data.get("poolIcon", "")) != "":
				pool_icon = str(data.get("poolIcon"))
			stacks = int(data.get("stacks", 0))
			is_max = bool(data.get("isMaxStacks", false))
		var icon_tex = Entity.get_action_icon_texture(act_key)
		if icon_tex != null:
			_spawn_damage_text("", col, icon_tex, true, act_key.to_lower(), stacks, is_max)
		else:
			var prefix = ("★%d " % stacks) if is_max else (("×%d " % stacks) if stacks > 0 else "")
			_spawn_damage_text(prefix + pool_icon, col, null, true, act_key.to_lower(), stacks, is_max)

func _on_combo_triggered(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var target_id = str(data.get("targetId", ""))
	var combos = data.get("combos", [])
	if typeof(combos) != TYPE_ARRAY or combos.is_empty():
		return

	var target_node = null
	for grp in ["enemies", "remote_players"]:
		for n in get_tree().get_nodes_in_group(grp):
			if is_instance_valid(n) and str(n.get("entity_id")) == target_id:
				target_node = n
				break
		if target_node:
			break

	for c in combos:
		if typeof(c) != TYPE_DICTIONARY: continue
		var act_key = str(c.get("actionKey", ""))
		var is_ammo = bool(c.get("isAmmo", false))
		var icon_tex = Entity.get_action_icon_texture(act_key, is_ammo)
		var bonus = int(c.get("bonusDamage", 0))
		var eff_val = int(c.get("effectValue", 0))
		var show_val = bonus if bonus > 0 else eff_val
		var stacks = int(c.get("stacks", 0))
		var is_max = bool(c.get("isMaxStacks", false))
		var pool_icon = str(c.get("poolIcon", ""))
		var txt := ""
		if icon_tex != null:
			txt = ("+" + str(show_val)) if show_val > 0 else ""
		else:
			var emoji = pool_icon if pool_icon != "" else "⚡"
			var st_txt = ("★%d " % stacks) if is_max else (("×%d " % stacks) if stacks > 0 else "")
			txt = (st_txt + emoji + " +" + str(show_val)) if show_val > 0 else (st_txt + emoji)
		var col = Color(str(c.get("color", "#ffe066")))
		if is_instance_valid(target_node) and target_node.has_method("_spawn_damage_text"):
			target_node._spawn_damage_text(txt, col, icon_tex, true, act_key.to_lower(), stacks, is_max)
		elif has_method("_spawn_damage_text"):
			_spawn_damage_text(txt, col, icon_tex, true, act_key.to_lower(), stacks, is_max)

func _exit_tree():
	_clear_cast_visual()
	if NetworkManager:
		var sig_map = {
			"login_success": _on_login_success,
			"cast_started": _on_remote_cast_started,
			"cast_cancelled": _on_remote_cast_cancelled,
			"inventory_data": _on_inventory_received,
			"slow_state": _on_slow_state,
			"stun_state": _on_stun_state,
			"root_state": _on_root_state,
			"silence_state": _on_silence_state,
			"environment_damaged": _on_environment_damaged,
			"status_effects_sync": _on_status_effects_sync,
			"config_updated": _on_config_updated_recalc,
			"connection_lost": _on_connection_lost_player,
			"ultimate_updated": _on_ultimate_updated,
			"ultimate_triggered": _on_ultimate_triggered,
			"ultimate_cd_refund": _on_ultimate_cd_refund,
			"combo_triggered": _on_combo_triggered,
			"combo_ready": _on_combo_ready,
			"combo_charges_sync": _on_combo_charges_sync,
			"combo_cooldown_refund": _on_combo_cooldown_refund,
			"basic_attack_updated": _on_basic_attack_updated,
			"basic_attack_performed": _on_basic_attack_performed,
			"basic_attack_hit": _on_basic_attack_hit
		}
		for s_name in sig_map:
			var cb: Callable = sig_map[s_name]
			if NetworkManager.has_signal(s_name) and NetworkManager.is_connected(s_name, cb):
				NetworkManager.disconnect(s_name, cb)
	super._exit_tree()

func get_basic_attacks_config() -> Dictionary:
	if GameConstants and typeof(GameConstants.BASIC_ATTACKS_CONFIG) == TYPE_DICTIONARY and not GameConstants.BASIC_ATTACKS_CONFIG.is_empty():
		return GameConstants.BASIC_ATTACKS_CONFIG
	if NetworkManager and typeof(NetworkManager.server_config) == TYPE_DICTIONARY:
		var raw: Variant = NetworkManager.server_config.get("basicAttacksConfig", {})
		if typeof(raw) == TYPE_DICTIONARY:
			return raw
	return {}

func get_basic_style_cfg() -> Dictionary:
	var cfg: Dictionary = get_basic_attacks_config()
	var styles: Variant = cfg.get("styles", {})
	if typeof(styles) == TYPE_DICTIONARY:
		if styles.has(equipped_basic_style) and typeof(styles[equipped_basic_style]) == TYPE_DICTIONARY:
			return styles[equipped_basic_style]
		var def_id: String = str(cfg.get("defaultStyleId", "melee_sable"))
		if styles.has(def_id) and typeof(styles[def_id]) == TYPE_DICTIONARY:
			return styles[def_id]
	return {
		"id": "melee_sable", "name": "Sable Orbital", "category": "melee",
		"damagePct": 105.0, "cooldownMs": 480.0, "range": 220.0, "comboLength": 3,
		"finisherDamagePct": 150.0, "comboResetMs": 2400.0, "allowMoveWhileAttacking": true
	}

func get_basic_passive_cfg() -> Dictionary:
	if equipped_basic_passive == "":
		return {}
	var cfg: Dictionary = get_basic_attacks_config()
	var passives: Variant = cfg.get("passives", {})
	if typeof(passives) == TYPE_DICTIONARY and passives.has(equipped_basic_passive):
		var p_entry: Variant = passives[equipped_basic_passive]
		if typeof(p_entry) == TYPE_DICTIONARY:
			return p_entry
	return {}

func _apply_basic_attack_dict(ba: Dictionary):
	var s_id: String = str(ba.get("styleId", "melee_sable")).strip_edges()
	if s_id != "":
		equipped_basic_style = s_id
	equipped_basic_passive = str(ba.get("passiveId", "")).strip_edges()
	var sc: Dictionary = get_basic_style_cfg()
	basic_combo_length = max(1, int(sc.get("comboLength", 3)))
	var max_prev: int = maxi(1, basic_combo_length - 1)
	if bool(sc.get("comboChargeOnMiss", false)):
		basic_required_hits = max_prev
	else:
		basic_required_hits = clampi(int(sc.get("comboRequiredHits", max_prev)), 1, max_prev)
	basic_combo_step = 0
	basic_finisher_ready = false
	basic_combo_expires_at_ms = 0
	basic_attack_changed.emit()

func _on_basic_attack_updated(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	var ba: Variant = data.get("basicAttack", data)
	if typeof(ba) == TYPE_DICTIONARY:
		_apply_basic_attack_dict(ba)

func _on_basic_attack_performed(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	if str(data.get("id", "")) != entity_id:
		return
	var new_step: int = int(data.get("step", basic_combo_step))
	basic_combo_length = max(1, int(data.get("comboLength", basic_combo_length)))
	var max_prev: int = maxi(1, basic_combo_length - 1)
	basic_required_hits = clampi(int(data.get("requiredHits", max_prev)), 1, max_prev)
	var cd_ms: float = float(data.get("cooldownMs", 450.0))
	var reset_ms: int = int(data.get("comboResetMs", 2500))
	basic_attack_max_cd = maxf(0.1, cd_ms / 1000.0)
	if bool(data.get("isFinisher", false)) or bool(data.get("comboFailed", false)):
		basic_combo_step = 0
		basic_finisher_ready = false
		basic_combo_expires_at_ms = 0
		if bool(data.get("comboFailed", false)):
			basic_attack_cd = maxf(basic_attack_cd, basic_attack_max_cd)
	else:
		basic_combo_step = clampi(new_step, 0, basic_required_hits)
		basic_finisher_ready = bool(data.get("finisherReady", false))
		if basic_combo_step > 0 or basic_finisher_ready:
			basic_combo_expires_at_ms = Time.get_ticks_msec() + reset_ms
		else:
			basic_combo_expires_at_ms = 0

func _on_basic_attack_hit(data):
	if typeof(data) != TYPE_DICTIONARY:
		return
	if bool(data.get("comboSync", false)):
		basic_combo_length = max(1, int(data.get("comboLength", basic_combo_length)))
		var max_prev_h: int = maxi(1, basic_combo_length - 1)
		basic_required_hits = clampi(int(data.get("requiredHits", max_prev_h)), 1, max_prev_h)
		var reset_ms_h: int = int(data.get("comboResetMs", 2500))
		if bool(data.get("comboFailed", false)):
			basic_combo_step = 0
			basic_finisher_ready = false
			basic_combo_expires_at_ms = 0
			var fail_cd_ms: float = float(data.get("cooldownMs", 0.0))
			if fail_cd_ms > 0.0:
				basic_attack_max_cd = maxf(basic_attack_max_cd, fail_cd_ms / 1000.0)
				basic_attack_cd = maxf(basic_attack_cd, fail_cd_ms / 1000.0)
		else:
			basic_combo_step = clampi(int(data.get("step", basic_combo_step)), 0, basic_required_hits)
			basic_finisher_ready = bool(data.get("finisherReady", false))
			if basic_combo_step > 0 or basic_finisher_ready:
				basic_combo_expires_at_ms = Time.get_ticks_msec() + reset_ms_h
			else:
				basic_combo_expires_at_ms = 0
		return
	if bool(data.get("caught", false)):
		var refund_ms: float = float(data.get("refundMs", 0.0))
		if refund_ms > 0.0:
			basic_attack_cd = maxf(0.0, basic_attack_cd - (refund_ms / 1000.0))
	elif data.has("label") and str(data.get("label", "")) != "":
		basic_passive_trigger_label = str(data.get("label", ""))
		basic_passive_trigger_until_ms = Time.get_ticks_msec() + 1400

func _get_basic_aim_context(override_angle: Variant = null, target_override: Node2D = null) -> Dictionary:
	var style_cfg: Dictionary = get_basic_style_cfg()
	var max_r: float = float(style_cfg.get("range", 500.0))
	var aim_angle: float = rotation
	var t_id: String = ""

	if override_angle != null and (override_angle is float or override_angle is int):
		aim_angle = float(override_angle)
	else:
		var chosen_target: Node2D = target_override
		var is_mob: bool = get_node_or_null("/root/SettingsManager") != null and SettingsManager.mobile_mode
		if not is_instance_valid(chosen_target) and is_instance_valid(_skill_controller) and _skill_controller.has_method("_get_active_hud_target"):
			var hud_t: Node2D = _skill_controller._get_active_hud_target()
			if is_instance_valid(hud_t) and is_mob:
				if global_position.distance_to(hud_t.global_position) <= max_r + 120.0:
					chosen_target = hud_t

		if is_instance_valid(chosen_target):
			t_id = str(chosen_target.get("entity_id"))
			aim_angle = (chosen_target.global_position - global_position).angle()
		elif not is_mob and is_instance_valid(_skill_controller) and _skill_controller.has_method("_screen_to_world_pos"):
			var mouse_world: Vector2 = _skill_controller._screen_to_world_pos(get_viewport().get_mouse_position())
			var diff_v: Vector2 = mouse_world - global_position
			if diff_v.length_squared() > 4.0:
				aim_angle = diff_v.angle()
		else:
			# En móvil sin target seleccionado, buscar enemigo más cercano dentro de rango
			var best_e: Node2D = null
			var best_d: float = max_r + 120.0
			for e in get_tree().get_nodes_in_group("enemies"):
				if is_instance_valid(e) and not e.get("is_dead") and e.visible:
					var d: float = global_position.distance_to(e.global_position)
					if d < best_d:
						best_d = d
						best_e = e
			if is_instance_valid(best_e):
				t_id = str(best_e.get("entity_id"))
				aim_angle = (best_e.global_position - global_position).angle()

	return {"angle": aim_angle, "targetId": t_id}

func trigger_basic_attack(override_angle: Variant = null, target_override: Node2D = null):
	if basic_attack_cd > 0.0:
		return
	if is_dead or is_stunned or strange_dimension_cc:
		return
	if is_polymorphed and not poly_can_use_skills:
		return
	if get_meta("skills_blocked", false):
		return
	if _is_safe_zone():
		return
	if get_node_or_null("/root/SettingsManager") and SettingsManager.cam_free_active and not SettingsManager.cam_free_orbit:
		return
	if is_casting:
		return
	if is_instance_valid(_skill_controller) and _skill_controller.is_aiming:
		return

	var style_cfg: Dictionary = get_basic_style_cfg()
	if not bool(style_cfg.get("enabled", true)):
		return

	var aim: Dictionary = _get_basic_aim_context(override_angle, target_override)
	var aim_angle: float = float(aim.get("angle", rotation))
	var t_id: String = str(aim.get("targetId", ""))

	var raw_cast_ms: float = float(style_cfg.get("castTimeMs", 0.0))
	if raw_cast_ms > 0.0:
		var eff_cast_ms: float = _apply_cast_reduction(raw_cast_ms, "basic:" + equipped_basic_style + ":castTimeMs")
		if eff_cast_ms > 0.0:
			var cast_payload_basic: Dictionary = {
				"styleId": equipped_basic_style,
				"targetId": t_id,
				"wasMoving": is_moving
			}
			if _start_cast(eff_cast_ms, "basic", aim_angle, cast_payload_basic):
				return

	_execute_basic_attack_immediate(aim_angle, t_id, is_moving)

func _execute_basic_attack_immediate(aim_angle: float, t_id: String, was_moving: bool):
	var style_cfg: Dictionary = get_basic_style_cfg()
	var allow_move: bool = bool(style_cfg.get("allowMoveWhileAttacking", true))
	if not allow_move:
		is_moving = false
		autopilot_enabled = false
		target_position = global_position
	if not is_moving:
		rotation = aim_angle

	var next_is_finisher: bool = (basic_combo_length <= 1) or (basic_finisher_ready and (basic_combo_expires_at_ms <= 0 or Time.get_ticks_msec() < basic_combo_expires_at_ms))
	var base_cd_ms: float = float(style_cfg.get("finisherCooldownMs", style_cfg.get("cooldownMs", 480.0))) if next_is_finisher else float(style_cfg.get("cooldownMs", 480.0))
	var cd_ms: float = maxf(100.0, base_cd_ms)
	var ts: Node = get_tree().get_first_node_in_group("talent_system")
	if is_instance_valid(ts) and ts.has_method("get_bonuses"):
		var b_dict: Variant = ts.call("get_bonuses")
		if typeof(b_dict) == TYPE_DICTIONARY:
			var fire_red: float = abs(float(b_dict.get("fire_rate_pct", 0.0)))
			cd_ms = maxf(90.0, cd_ms * maxf(0.25, 1.0 - minf(0.75, fire_red)))

	basic_attack_max_cd = cd_ms / 1000.0
	basic_attack_cd = basic_attack_max_cd
	last_combat_time = Time.get_ticks_msec()

	if AudioManager and AudioManager.has_method("play_basic_attack_sound"):
		AudioManager.play_basic_attack_sound(style_cfg, global_position, next_is_finisher, basic_combo_step + 1, false)
	else:
		var snd_path: String = str(style_cfg.get("sound", ""))
		if not snd_path.is_empty() and AudioManager and AudioManager.has_method("play_sfx_path"):
			var pct: float = float(style_cfg.get("soundVolumePercent", 75.0))
			var vol_db: float = linear_to_db(clampf(pct / 100.0, 0.0001, 1.0))
			AudioManager.play_sfx_path(snd_path, global_position, vol_db, float(style_cfg.get("soundMaxDist", 1000.0)))

	if NetworkManager:
		NetworkManager.send_event("playerBasicAttack", {
			"angle": aim_angle,
			"targetId": t_id,
			"isMoving": was_moving
		})

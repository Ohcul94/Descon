extends Resource
class_name SphereSkill

@export var skill_id: String = "" # Identificador único para evitar crisis de identidad
@export var skill_name: String = "Habilidad"
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var type: String = "Utilidad" # Utilidad, Defensa, Curación
# v2.9: Propiedades dinámicas que priorizan el catálogo de Constants.gd (Admin Sync)
var cooldown: float:
	get:
		if GameConstants and "SKILLS_DATA" in GameConstants and GameConstants.SKILLS_DATA.has(skill_name):
			var cd_val = GameConstants.SKILLS_DATA[skill_name].get("cd", _cooldown)
			if cd_val != null:
				return float(cd_val)
		return float(_cooldown)
	set(v):
		_cooldown = float(v) if v != null else 5.0

var power_value: float:
	get:
		if GameConstants and "SKILLS_DATA" in GameConstants and GameConstants.SKILLS_DATA.has(skill_name):
			var data = GameConstants.SKILLS_DATA[skill_name]
			if typeof(data) == TYPE_DICTIONARY:
				if skill_name in ["TURBO-IMPULSO", "HYPER-DASH"] and data.has("speed") and data["speed"] != null:
					return float(data["speed"])
				for k in ["amount", "heal_amount", "speed", "range", "duration", "slow_amount", "reflect_mult", "revive_hp_pct", "taunt_duration"]:
					if data.has(k) and data[k] != null:
						return float(data[k])
		return float(_power_value)
	set(v):
		_power_value = float(v) if v != null else 10.0

var _cooldown: float = 5.0
var _power_value: float = 10.0

# v200.7: Esta función será llamada por el SpheresManager
func activate(player: CharacterBody2D):
	print("[SKILL] Activando: ", skill_name)
	# La lógica específica se implementará en las subclases o se manejará por tipo
	match type:
		"Utilidad":
			_apply_utility(player)
		"Defensa":
			_apply_defense(player)
		"Curación":
			_apply_healing(player)

func _apply_utility(player):
	var skills_cfg: Dictionary = {}
	if NetworkManager and "server_config" in NetworkManager and typeof(NetworkManager.server_config) == TYPE_DICTIONARY and NetworkManager.server_config.has("skillsData"):
		var srv_skills = NetworkManager.server_config["skillsData"]
		if typeof(srv_skills) == TYPE_DICTIONARY:
			skills_cfg = srv_skills
	if skills_cfg.is_empty() and GameConstants and "SKILLS_DATA" in GameConstants:
		skills_cfg = GameConstants.SKILLS_DATA
	if skill_name == "HYPER-DASH":
		var s_data = skills_cfg.get("HYPER-DASH", {})
		var spd = float(s_data.get("speed", power_value))
		var dur_ms = float(s_data.get("duration", 600.0))
		if dur_ms > 0.0 and dur_ms < 50.0:
			dur_ms *= 1000.0
		if player.has_method("_apply_dash"):
			player._apply_dash(spd, dur_ms / 1000.0)
		elif player.has_method("play_skill_vfx"):
			player.play_skill_vfx("HYPER-DASH", spd, s_data)
	elif skill_name == "TURBO-IMPULSO":
		var s_data = skills_cfg.get("TURBO-IMPULSO", {})
		if player.has_method("_apply_progressive_turbo"):
			player._apply_progressive_turbo(s_data)
		elif player.has_method("play_skill_vfx"):
			player.play_skill_vfx("TURBO-IMPULSO", power_value, s_data)
	elif skill_name == "INVULNERABILIDAD":
		if player.has_method("play_skill_vfx"):
			player.play_skill_vfx("INVULNERABILIDAD", 2.0)

func _apply_defense(player):
	if "current_shield" in player:
		var ms = player.get("max_shield")
		if ms == null: ms = 1000.0
		var available = max(0.0, ms - player.current_shield)
		var actual_heal = min(power_value, available)
		
		if actual_heal > 0: 
			player.current_shield += actual_heal
			if player.has_method("_update_tags"): player._update_tags()
			if player.has_method("_emit_stats"): player._emit_stats()
		
		if player.has_method("play_skill_vfx"): 
			player.play_skill_vfx(skill_name, actual_heal)

func _apply_healing(player):
	if "current_hp" in player:
		var mh = player.get("max_hp")
		if mh == null: mh = 3000.0
		var heal_mult := 1.0
		var heal_flat := 0.0
		var ts = player.get_tree().get_first_node_in_group("talent_system")
		if is_instance_valid(ts) and ts.has_method("get_bonuses"):
			var bonuses = ts.get_bonuses()
			heal_mult += float(bonuses.get("heal_pct", 0.0))
			heal_flat += float(bonuses.get("heal_pct_flat", 0.0))
		var boosted := maxf(0.0, power_value * heal_mult + heal_flat)
		var available = max(0.0, mh - player.current_hp)
		var actual_heal = min(boosted, available)

		if actual_heal > 0:
			player.current_hp += actual_heal
			if player.has_method("_update_tags"): player._update_tags()
			if player.has_method("_emit_stats"): player._emit_stats()

		if player.has_method("play_skill_vfx"):
			player.play_skill_vfx(skill_name, actual_heal)

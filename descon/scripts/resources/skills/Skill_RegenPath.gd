extends SphereSkill
class_name Skill_RegenPath

@export var heal_per_tick: float = 60.0
@export var duration_sec: float = 5.0
@export var tick_interval_sec: float = 1.0

func _init():
	skill_name = "NANO-REGENERACIÓN"
	description = "Inyecta nanobots que reparan el casco de forma continua."
	type = "Curación"
	power_value = 300.0
	cooldown = 12.0

func activate(player: CharacterBody2D):
	if "hp_regen" in player:
		# Temporal HP regen buff
		print("[SKILL] Nano-Regeneración activada")
	super.activate(player)

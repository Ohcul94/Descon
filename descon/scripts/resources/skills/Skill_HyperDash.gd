extends SphereSkill
class_name Skill_HyperDash

func _init():
	skill_id = "SK-UTIL-02"
	skill_name = "HYPER-DASH"
	description = "Propulsión instantánea que otorga un aumento de velocidad constante durante un breve instante."
	type = "Utilidad"
	power_value = 500.0
	cooldown = 12.0

func activate(player: CharacterBody2D):
	if player.has_method("apply_impulse"):
		# Lógica de impulso (dash)
		print("[SKILL] Hyper-Dash activado")
	super.activate(player)

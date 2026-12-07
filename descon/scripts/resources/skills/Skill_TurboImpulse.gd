extends SphereSkill
class_name Skill_TurboImpulse

func _init():
	skill_id = "SK-UTIL-01"
	skill_name = "TURBO-IMPULSO"
	description = "Acelera progresivamente los motores hasta alcanzar una velocidad extra máxima y luego desciende de forma gradual."
	type = "Utilidad"
	power_value = 280.0

func activate(player: CharacterBody2D):
	super.activate(player)

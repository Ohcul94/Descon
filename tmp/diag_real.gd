extends SceneTree
func _init():
	var lines = []
	for p in [
		"res://Mapas/editor_3d/MapEditor3D_1_Loby.tscn",
		"res://Mapas/editor_3d/MapEditor3D_6_Mapa_6.tscn",
		"res://assets/Crafteo/Recolectables/3D/Individuales/Comestible.glb",
		"res://assets/Mascotas de Tutoriales/K.O.B.I/3D/K.O.B.I.glb",
		"res://assets/Enemigos/3D/Enemigo 16/Enemigo 16.glb",
		"res://assets/Enemigos/3D/Bosses/Boss11/Gusano+Interdimensional.glb"
	]:
		var r = ResourceLoader.load(p)
		var ok_inst = false
		if r is PackedScene:
			var inst = r.instantiate()
			ok_inst = is_instance_valid(inst)
			if inst: inst.free()
		lines.append(p + " loaded=" + str(r != null) + " inst=" + str(ok_inst))
	var f = FileAccess.open("e:/Descon/tmp/diag_out.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	quit()
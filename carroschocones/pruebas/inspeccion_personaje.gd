extends Node
## Vuelca el árbol del personaje importado a pruebas/capturas/arbol_personaje.txt (solo diagnóstico).

func _ready() -> void:
	var f := FileAccess.open("res://pruebas/capturas/arbol_personaje.txt", FileAccess.WRITE)
	var escena: PackedScene = load("res://personajes/personaje_base.glb")
	var n := escena.instantiate()
	add_child(n)
	_volcar(n, 0, f)
	var anims := n.find_children("*", "AnimationPlayer", true, false)
	if anims.size() > 0:
		f.store_line("ANIMACIONES: " + str((anims[0] as AnimationPlayer).get_animation_list()))
	var sk := n.find_children("*", "Skeleton3D", true, false)
	if sk.size() > 0:
		var nombres := []
		for i in (sk[0] as Skeleton3D).get_bone_count():
			nombres.append((sk[0] as Skeleton3D).get_bone_name(i))
		f.store_line("HUESOS: " + str(nombres))
	f.close()
	get_tree().quit()


func _volcar(n: Node, d: int, f: FileAccess) -> void:
	var extra := ""
	if n is BoneAttachment3D:
		extra = " hueso=" + (n as BoneAttachment3D).bone_name
	if n is MeshInstance3D:
		var mats := []
		for s in (n as MeshInstance3D).mesh.get_surface_count():
			var m := (n as MeshInstance3D).mesh.surface_get_material(s)
			mats.append(m.resource_name if m else "-")
		extra = " mats=" + str(mats)
	f.store_line("  ".repeat(d) + n.name + " [" + n.get_class() + "]" + extra + "  path=" + str(n.get_path()))
	for c in n.get_children():
		_volcar(c, d + 1, f)

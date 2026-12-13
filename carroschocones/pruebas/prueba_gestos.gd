extends Node
## Prueba automática de los gestos de las manos (dedos). Capturas g01..g02 en pruebas/capturas.

const PISTA := preload("res://escenas/pista_prueba.tscn")
const PERSONAJE := preload("res://personajes/PersonajeBase.tscn")

var cam: Camera3D


func _ready() -> void:
	var pista: Node3D = PISTA.instantiate()
	add_child(pista)
	var camioneta = pista.get_node("Camioneta")
	camioneta.controles_locales = false
	camioneta.freeze = true
	cam = Camera3D.new()
	pista.add_child(cam)
	_correr.call_deferred(pista, camioneta)


func _correr(pista: Node3D, camioneta) -> void:
	var pares := [["abierta", "puno"], ["senalar", "pulgar_arriba"], ["paz", "rock"], ["ok", "saludo"]]
	var base: Vector3 = camioneta.to_global(Vector3(0, 0, 5.0))
	var fila := []
	for i in pares.size():
		var p = PERSONAJE.instantiate()
		pista.add_child(p)
		p.global_position = base + camioneta.global_basis.x * (0.9 - i * 0.6)
		p.rotation.y = camioneta.rotation.y
		p.humor_automatico = false
		fila.append(p)
	await get_tree().create_timer(0.3).timeout
	for i in pares.size():
		fila[i].set_gesto_mano("L", pares[i][0])
		fila[i].set_gesto_mano("R", pares[i][1])
	await get_tree().create_timer(0.8).timeout
	var mira: Vector3 = base + Vector3(0, 0.42, 0) + camioneta.global_basis.z * 0.2
	cam.fov = 40
	cam.global_position = mira + camioneta.global_basis.z * 1.6 + Vector3(0, 0.5, 0)
	cam.look_at(mira, Vector3.UP)
	cam.current = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://pruebas/capturas/g01_gestos.png"))
	# de cerca: el primero (abierta / puño)
	var m: Vector3 = fila[1].global_position + Vector3(0, 0.42, 0) + camioneta.global_basis.z * 0.2
	cam.fov = 35
	cam.global_position = m + camioneta.global_basis.z * 0.6 + Vector3(0, 0.25, 0)
	cam.look_at(m, Vector3.UP)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://pruebas/capturas/g02_gestos_cerca.png"))
	print("PRUEBA TERMINADA")
	get_tree().quit()

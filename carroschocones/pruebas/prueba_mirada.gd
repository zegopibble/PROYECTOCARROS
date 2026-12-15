extends Node
## Prueba automática: primera persona de los 3 (teclas 1/2/3) y mirar con el mouse.
## Capturas m01..m07 y reporte_mirada.txt en pruebas/capturas.

const PISTA := preload("res://escenas/pista_prueba.tscn")

var camioneta
var trip
var _log: FileAccess


func _ready() -> void:
	_log = FileAccess.open("res://pruebas/capturas/reporte_mirada.txt", FileAccess.WRITE)
	var pista: Node3D = PISTA.instantiate()
	add_child(pista)
	camioneta = pista.get_node("Camioneta")
	# las pruebas necesitan ver por los ojos del conductor (en el juego real va a oscuras)
	if camioneta.get_node_or_null("Tripulacion"):
		camioneta.get_node("Tripulacion").conductor_a_oscuras = false
	camioneta.controles_locales = false
	camioneta.freeze = true
	trip = camioneta.get_node("Tripulacion")
	_correr.call_deferred()


func _guardar(nombre: String) -> void:
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://pruebas/capturas/%s.png" % nombre))
	_log.store_line("CAPTURA %s  camara=%s jugador_local=%d primera_persona=%s" % [nombre, get_viewport().get_camera_3d().name, trip.jugador_local, _fp()])
	_log.flush()


func _fp() -> Array:
	var r := []
	for rol in trip.personajes:
		r.append(trip.personajes[rol].primera_persona_local)
	return r


func _correr() -> void:
	await get_tree().create_timer(1.0).timeout
	var nombres := {1: "conductor", 2: "pedales", 3: "mapa"}
	var n := 1
	for rol in [1, 2, 3]:
		trip.ver_como(rol)
		for i in 3:
			await get_tree().process_frame
		trip._yaw = 0.0
		trip._pitch = 0.0
		await _guardar("m0%d_%s_frente" % [n, nombres[rol]])
		n += 1
	# mirar a la izquierda y abajo como el de pedales, y a la derecha como el del mapa
	trip.ver_como(2)
	for i in 3:
		await get_tree().process_frame
	trip._yaw = deg_to_rad(70)
	trip._pitch = deg_to_rad(-20)
	await _guardar("m04_pedales_mira_izquierda")
	trip.ver_como(3)
	for i in 3:
		await get_tree().process_frame
	trip._yaw = deg_to_rad(-80)
	trip._pitch = deg_to_rad(10)
	await _guardar("m05_mapa_mira_derecha")
	# el conductor voltea a ver al del mapa; desde afuera se ve que gira la cabeza
	trip.ver_como(1)
	for i in 3:
		await get_tree().process_frame
	trip._yaw = deg_to_rad(-80)
	trip._pitch = 0.0
	await _guardar("m06_conductor_mira_al_mapa")
	var cam := Camera3D.new()
	camioneta.get_parent().add_child(cam)
	for nn in camioneta.find_children("*", "MeshInstance3D", true, false):
		var nm := String(nn.name)
		for k in ["Parabrisas", "Grieta", "grieta"]:
			if k in nm:
				nn.visible = false
	# fija la mirada del conductor aunque la cámara de prueba ya no sea la suya
	trip.personajes[1].set_mirada(deg_to_rad(-80), 0.0)
	cam.global_position = camioneta.to_global(Vector3(0.1, 1.8, 2.0))
	cam.look_at(camioneta.to_global(Vector3(0.1, 1.3, -0.1)), Vector3.UP)
	cam.fov = 45
	cam.current = true
	for i in 3:
		await get_tree().process_frame
	trip.personajes[1].set_mirada(deg_to_rad(-80), 0.0)
	await _guardar("m07_afuera_conductor_volteando")
	_log.store_line("PRUEBA TERMINADA")
	_log.close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().quit()

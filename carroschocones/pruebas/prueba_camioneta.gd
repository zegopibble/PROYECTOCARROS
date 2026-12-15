extends Node
## Prueba automática de la camioneta (no es parte del juego).
## Carga pista_prueba, maneja sola hacia el muro, toma capturas y reporta el
## estado de las piezas en la salida. Las capturas quedan en res://pruebas/capturas/.

const PISTA := preload("res://escenas/pista_prueba.tscn")

var pista: Node3D
var camioneta  # sin tipo: usa variables de carro.gd
var danos
var cam_foto: Camera3D
var _log: FileAccess


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://pruebas/capturas"))
	_log = FileAccess.open("res://pruebas/capturas/reporte.txt", FileAccess.WRITE)
	pista = PISTA.instantiate()
	add_child(pista)
	camioneta = pista.get_node("Camioneta")
	# las pruebas necesitan ver por los ojos del conductor (en el juego real va a oscuras)
	if camioneta.get_node_or_null("Tripulacion"):
		camioneta.get_node("Tripulacion").conductor_a_oscuras = false
	danos = camioneta.get_node("DanosCamioneta")
	camioneta.controles_locales = false
	danos.pieza_desprendida.connect(func(t, n): _escribir("  >> SE DESPRENDIO %s (%s)" % [n, t]))
	danos.pieza_danada.connect(func(t, n, e): _escribir("  >> DANADA %s (%s): %s" % [n, t, e]))
	danos.vidrio_agrietado.connect(func(n, nv): _escribir("  >> VIDRIO AGRIETADO %s nivel %d" % [n, nv]))
	danos.vidrio_roto.connect(func(n): _escribir("  >> VIDRIO ROTO %s" % n))
	danos.abollado.connect(func(n, pr, v, pl): _escribir("  >> ABOLLADO %s prof=%.2f vertices=%d en %s" % [n, pr, v, pl.snapped(Vector3.ONE * 0.01)]))
	danos.fase_desgaste_cambiada.connect(func(f): _escribir("  >> FASE %d" % f))
	cam_foto = Camera3D.new()
	cam_foto.fov = 55
	pista.add_child(cam_foto)
	_correr.call_deferred()


func _foto_externa(nombre: String, desde: Vector3, mira := Vector3(0, 1.2, 0)) -> void:
	cam_foto.global_position = camioneta.to_global(desde)
	cam_foto.look_at(camioneta.to_global(mira), Vector3.UP)
	cam_foto.current = true
	await _capturar(nombre)


func _foto_camara(nombre: String, cam: Camera3D) -> void:
	cam.current = true
	await _capturar(nombre)


func _capturar(nombre: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://pruebas/capturas/%s.png" % nombre))
	_escribir("CAPTURA " + nombre)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _reporte(etiqueta: String) -> void:
	var sueltas := []
	for p in danos.piezas:
		var e: int = danos.piezas[p]["estado"]
		if e != 0:
			sueltas.append("%s=%s" % [danos.piezas[p]["tipo"], ["INTACTA", "COLGANDO", "ABIERTA", "SUELTA", "AGRIETADA"][e]])
	_escribir("REPORTE %s | pos=%s vel=%.1f km/h vida=%.1f fase=%d ruedas=%d | %s" % [
		etiqueta, camioneta.global_position.snapped(Vector3.ONE * 0.1),
		camioneta.linear_velocity.length() * 3.6, camioneta.vida_actual, danos.fase,
		danos.ruedas.size(), ", ".join(sueltas)])


func _correr() -> void:
	await _esperar(2.0)
	_reporte("inicio")
	_escribir("PIEZAS %d CAMARAS %d DEFORMABLES %s" % [danos.piezas.size(), danos._camaras.size(), str(danos._deformables.keys().map(func(m): return m.name))])
	await _foto_externa("01_exterior_frente", Vector3(4.5, 2.2, 6.5))
	var capo: Node3D = camioneta.find_child("DET_Capo", true, false)
	capo.visible = false
	await _foto_externa("00_motor", Vector3(1.2, 2.9, 3.4), Vector3(0, 0.9, 1.5))
	capo.visible = true
	await _foto_externa("16_cristales", Vector3(3.2, 1.9, 1.2), Vector3(0, 1.6, -0.1))
	# romper la ventana del conductor con la camioneta parada para ver los fragmentos
	var ventana: Node3D = camioneta.find_child("DET_Ventana_I", true, false)
	danos._romper_vidrio(ventana, camioneta.global_basis.x)
	await _esperar(0.2)
	await _foto_externa("18_fragmentos_ventana", Vector3(3.4, 1.6, 0.4), Vector3(1.0, 1.1, 0.0))
	await _esperar(1.6)
	await _foto_externa("19_fragmentos_suelo", Vector3(3.0, 1.5, 1.2), Vector3(1.4, 0.0, 0.0))
	camioneta.reiniciar()
	await _esperar(0.5)
	await _foto_externa("02_exterior_atras", Vector3(-4.0, 2.5, -6.5))
	for cam in danos._camaras:
		if cam.get_parent() != camioneta:
			await _foto_camara("03_cabina_" + cam.name, cam)

	# cámara libre: activarla, girar alrededor y acercar como lo haría el mouse
	var libre = camioneta.get_node("CamaraLibre")
	libre.alternar()
	libre._yaw = 150.0
	libre._pitch = -12.0
	libre.distancia = 7.0
	await _esperar(0.6)
	await _capturar("09_camara_libre_frente")
	libre._yaw = 300.0
	await _esperar(0.4)
	await _capturar("10_camara_libre_lado")
	libre.alternar()
	_escribir("CAMARA LIBRE OK activa=%s" % libre.activa)

	# a manejar: acelerador a fondo, derecho hacia las cajas y el muro
	camioneta.input_pedales = 1.0
	camioneta.get_node("Camara").current = true
	var t := 0.0
	var foto := 0
	while t < 22.0:
		await _esperar(0.5)
		t += 0.5
		camioneta.input_volante = 0.0
		if int(t * 2) % 6 == 0:
			_reporte("t=%.1f" % t)
		if camioneta.global_position.z > 120.0 and foto == 0:
			foto = 1
			await _foto_externa("04_antes_del_choque", Vector3(6, 3, 4))
			camioneta.get_node("Camara").current = true
		if camioneta.global_position.z > 136.0 or (t > 4.0 and camioneta.linear_velocity.length() < 1.0):
			break
	await _esperar(0.15)
	await _foto_externa("04b_fragmentos_cayendo", Vector3(3.5, 2.2, 1.0), Vector3(0, 1.3, 1.0))
	await _esperar(0.85)
	await _foto_externa("04c_fragmentos_suelo", Vector3(3.2, 2.4, 1.8), Vector3(0.6, 0.6, 2.8))
	_reporte("despues_choque")
	await _foto_externa("05_despues_choque_frente", Vector3(5, 3, -6), Vector3(0, 1, 2))
	# retroceder un poco para ver el frente abollado de cerca
	_teletransportar(camioneta.global_transform.translated(Vector3(0, 0.2, -4)))
	await _esperar(0.8)
	await _foto_externa("05b_frente_abollado", Vector3(2.2, 1.7, 5.2), Vector3(0, 0.9, 2.2))
	await _foto_externa("06_despues_choque_lado", Vector3(-7, 2.5, 0))
	for cam in danos._camaras:
		if cam.name == "CAM_Conductor":
			await _foto_camara("07_conductor_despues", cam)

	# forzar fase 3 del desgaste para ver humo negro y vapor
	camioneta.input_pedales = 0.0
	camioneta.vida_actual = 25.0
	await _esperar(2.5)
	_reporte("fase3")
	await _foto_externa("08_fase3_humo", Vector3(6, 3.5, -5), Vector3(0, 2, 0))
	# reiniciar (tecla R): todo debe volver a su lugar, abolladuras incluidas
	camioneta.reiniciar()
	await _esperar(1.0)
	_reporte("reiniciada")
	await _foto_externa("11_reparada", Vector3(4.5, 2.2, 6.5))

	# golpe lateral: la camioneta se desliza de costado contra el muro lateral (x = 29.5)
	_teletransportar(Transform3D(Basis(), Vector3(24, 0.5, 40)))
	await get_tree().physics_frame
	camioneta.linear_velocity = Vector3(14, 0, 0)
	await _esperar(1.2)
	_reporte("golpe_lateral")
	_teletransportar(Transform3D(camioneta.global_basis, Vector3(23, 0.6, 40)))
	await _esperar(0.8)
	await _foto_externa("12_golpe_lateral", Vector3(4.0, 1.8, 2.5), Vector3(0, 0.9, 0))
	await _foto_externa("13_golpe_lateral_atras", Vector3(3.0, 2.2, -4.5), Vector3(0, 0.9, 0))
	await _foto_externa("14_golpe_lateral_cerca", Vector3(2.6, 1.3, 0.6), Vector3(0.9, 0.9, 0.3))
	await _foto_externa("17_ventana_rota", Vector3(3.0, 1.8, 0.2), Vector3(0.9, 1.6, 0.1))
	# abolladura forzada a media puerta del conductor (comprobar que se dibuja)
	danos.abollar(camioneta.to_global(Vector3(1.0, 1.0, 0.0)), -camioneta.global_basis.x, 15.0, 0.3)
	await _esperar(0.3)
	await _foto_externa("15_abolladura_forzada", Vector3(2.6, 1.3, 0.6), Vector3(0.9, 0.9, 0.3))
	_escribir("PRUEBA TERMINADA")
	_log.close()
	await _esperar(0.5)
	get_tree().quit()


func _escribir(texto: String) -> void:
	print(texto)
	if _log:
		_log.store_line(texto)
		_log.flush()


func _teletransportar(t: Transform3D) -> void:
	var rid: RID = camioneta.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	camioneta.global_transform = t

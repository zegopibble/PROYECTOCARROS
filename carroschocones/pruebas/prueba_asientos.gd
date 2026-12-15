extends Node
## Prueba automática: piernas contra los asientos, pies en los pedales y cabeza visible fuera de la
## primera persona. Escribe pruebas/capturas/reporte_asientos.txt y capturas a01..a05.

const PISTA := preload("res://escenas/pista_prueba.tscn")

var camioneta
var trip
var cam: Camera3D
var _log: FileAccess


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://pruebas/capturas"))
	_log = FileAccess.open("res://pruebas/capturas/reporte_asientos.txt", FileAccess.WRITE)
	var pista: Node3D = PISTA.instantiate()
	add_child(pista)
	camioneta = pista.get_node("Camioneta")
	# las pruebas necesitan ver por los ojos del conductor (en el juego real va a oscuras)
	if camioneta.get_node_or_null("Tripulacion"):
		camioneta.get_node("Tripulacion").conductor_a_oscuras = false
	camioneta.controles_locales = false
	camioneta.freeze = true
	trip = camioneta.get_node("Tripulacion")
	cam = Camera3D.new()
	pista.add_child(cam)
	_correr.call_deferred()


func _escribir(t: String) -> void:
	print(t)
	_log.store_line(t)
	_log.flush()


func _foto(nombre: String, desde: Vector3, mira: Vector3, fov := 50.0) -> void:
	cam.fov = fov
	cam.global_position = camioneta.to_global(desde)
	cam.look_at(camioneta.to_global(mira), Vector3.UP)
	cam.current = true
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://pruebas/capturas/%s.png" % nombre))
	_escribir("CAPTURA " + nombre)


func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _hueso(p, nombre: String) -> Vector3:
	var sk: Skeleton3D = p.esqueleto
	return camioneta.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(nombre)).origin)


func _correr() -> void:
	await _esperar(1.0)
	# ---- cabeza: cámara de cabina -> primera persona; cámara libre / seguimiento -> todos con cabeza
	var danos = camioneta.get_node("DanosCamioneta")
	danos.siguiente_camara()   # CAM_Conductor
	await _esperar(0.2)
	_escribir("CON CAM_Conductor: %s" % [_fp()])
	var libre: Camera3D = camioneta.get_node("CamaraLibre")
	libre.current = true
	await _esperar(0.2)
	_escribir("CON CamaraLibre:   %s" % [_fp()])
	danos.siguiente_camara()   # CAM_Pedales
	await _esperar(0.2)
	_escribir("CON CAM_Pedales:   %s" % [_fp()])
	cam.current = true
	await _esperar(0.2)
	_escribir("CON camara de prueba: %s" % [_fp()])

	# ---- posiciones de rodillas y pies (coordenadas de la camioneta)
	for rol in trip.personajes:
		var p = trip.personajes[rol]
		var t := []
		for h in ["Mano_L", "Mano_R", "Pie_L", "Pie_R"]:
			t.append("%s %s" % [h, _hueso(p, h).snapped(Vector3.ONE * 0.01)])
		_escribir("ROL %d: %s" % [rol, t])
	for n in ["Pedal_Freno", "Pedal_Acelerador"]:
		var nd: Node3D = camioneta.find_child(n, true, false)
		_escribir("%s en %s (%s, hijos %s)" % [n, camioneta.to_local(nd.global_position).snapped(Vector3.ONE * 0.01), nd.get_class(), nd.get_child_count()])
	var pp = trip.personajes[2].esqueleto.get_node_or_null("PiesPedales")
	if pp:
		_escribir("APOYO pies (local pedal): %s  listo=%s activo=%s" % [pp._apoyo, pp._listo, pp.active])

	# ---- quitar carrocería, puertas y vidrios para ver la cabina por dentro
	for n in camioneta.find_children("*", "MeshInstance3D", true, false):
		var nm := String(n.name)
		for k in ["Carroceria", "Puerta", "Ventana", "Parabrisas", "Vidrio", "Techo", "Grieta", "grieta", "Marco", "Espejo", "Retrovisor_D", "Retrovisor_I"]:
			if k in nm:
				n.visible = false
	await _foto("a06_frente_cabina", Vector3(0.0, 1.75, 1.9), Vector3(0.0, 1.3, -0.1), 50.0)
	await _foto("a07_desde_arriba", Vector3(0.0, 3.2, 0.05), Vector3(0.0, 1.0, 0.0), 50.0)
	await _foto("a01_lado_conductor", Vector3(1.9, 1.35, 0.0), Vector3(0.0, 1.0, 0.0), 55.0)
	await _foto("a02_lado_mapa", Vector3(-1.9, 1.35, 0.0), Vector3(0.0, 1.0, 0.0), 55.0)
	trip.personajes[1].visible = false
	await _foto("a03_pedales_sueltos", Vector3(1.5, 1.25, 0.25), Vector3(0.0, 1.0, 0.2), 50.0)
	var acel: Node3D = camioneta.find_child("Pedal_Acelerador", true, false)
	var freno_n: Node3D = camioneta.find_child("Pedal_Freno", true, false)
	var tope_a: Vector3 = camioneta.to_local(acel.global_transform * Vector3(0, 0.42, 0))
	camioneta.input_pedales = 1.0
	await _esperar(0.4)
	var tope_a2: Vector3 = camioneta.to_local(acel.global_transform * Vector3(0, 0.42, 0))
	_escribir("ACELERADOR suelto %s -> pisado %s (y baja: %s)" % [tope_a.snapped(Vector3.ONE * 0.01), tope_a2.snapped(Vector3.ONE * 0.01), tope_a2.y < tope_a.y])
	await _foto("a04_pisa_acelerador", Vector3(1.5, 1.25, 0.25), Vector3(0.0, 1.0, 0.2), 50.0)
	camioneta.input_pedales = -1.0
	await _esperar(0.4)
	await _foto("a05_pisa_freno", Vector3(1.5, 1.25, 0.25), Vector3(0.0, 1.0, 0.2), 50.0)
	camioneta.input_pedales = 0.0
	_escribir("PRUEBA TERMINADA")
	_log.close()
	await _esperar(0.3)
	get_tree().quit()


func _fp() -> Array:
	var r := []
	for rol in trip.personajes:
		r.append(trip.personajes[rol].primera_persona_local)
	return r

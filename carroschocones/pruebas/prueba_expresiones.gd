extends Node
## Prueba automática: expresiones, parpadeo, pedales/mapa en espera y manos del conductor en el volante.
## Escribe pruebas/capturas/reporte_expresiones.txt y capturas e01..e05.

const PISTA := preload("res://escenas/pista_prueba.tscn")
const PERSONAJE := preload("res://personajes/PersonajeBase.tscn")

var camioneta
var trip
var cam: Camera3D
var _log: FileAccess


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://pruebas/capturas"))
	_log = FileAccess.open("res://pruebas/capturas/reporte_expresiones.txt", FileAccess.WRITE)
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


func _guardar(nombre: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://pruebas/capturas/%s.png" % nombre))
	_escribir("CAPTURA " + nombre)


func _foto(nombre: String, desde: Vector3, mira: Vector3, fov := 50.0) -> void:
	cam.fov = fov
	cam.global_position = desde
	cam.look_at(mira, Vector3.UP)
	cam.current = true
	await _guardar(nombre)


func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _correr() -> void:
	await _esperar(1.0)
	for rol in trip.personajes:
		var p = trip.personajes[rol]
		_escribir("ROL %d %s anim=%s velocidad=%.2f expresion=%s" % [rol, p.name, p.animador.current_animation, p.animador.speed_scale, p.expresion])
	_escribir("MANOS VOLANTE: %s" % (trip.personajes[1].esqueleto.get_node_or_null("ManosVolante") != null))

	# ---- fila de caras con cada expresión (sin parpadeo)
	var nombres := ["feliz", "contento", "neutral", "concentrado", "enojado", "triste", "sorprendido", "asustado", "aburrido"]
	var fila := []
	var base: Vector3 = camioneta.to_global(Vector3(0, 0, 5.0))
	var ancho := 0.62
	for i in nombres.size():
		var p = PERSONAJE.instantiate()
		camioneta.get_parent().add_child(p)
		var fila_i := i / 5
		var col := i % 5
		var n_en_fila := 5 if fila_i == 0 else 4
		p.global_position = base + camioneta.global_basis.x * ((n_en_fila - 1) * 0.5 * ancho - col * ancho) + camioneta.global_basis.z * (-1.3 * fila_i)
		p.rotation.y = camioneta.rotation.y
		p.animar_por_rol = false
		p.parpadear = false
		p.reproducir("Idle_Sentado", 0.0)
		p.set_expresion(nombres[i], 0.0)
		fila.append(p)
	await _esperar(0.8)
	for p in fila:
		p.animador.pause()
	var c1: Vector3 = base + Vector3(0, 0.88, 0)
	await _foto("e01_expresiones_1", c1 + camioneta.global_basis.z * 2.2, c1, 40.0)
	var c2: Vector3 = base + Vector3(0, 0.88, 0) - camioneta.global_basis.z * 1.3
	for i in 5:
		fila[i].visible = false
	await _foto("e02_expresiones_2", c2 + camioneta.global_basis.z * 2.0, c2, 40.0)
	for i in 5:
		fila[i].visible = true

	# ---- parpadeo: muestras de Ojos_Cerrados del conductor durante 6 s
	var c = trip.personajes[1]
	var parpadeos := 0
	var cerrado := false
	for i in 120:
		await _esperar(0.05)
		var v := 0.0
		for par in c._formas.get("Ojos_Cerrados", []):
			v = maxf(v, par[0].get_blend_shape_value(par[1]))
		if v > 0.8 and not cerrado:
			parpadeos += 1
		cerrado = v > 0.8
	_escribir("PARPADEOS EN 6 s: %d" % parpadeos)
	var exprs := {}
	for rol in trip.personajes:
		exprs[rol] = trip.personajes[rol].expresion
	_escribir("EXPRESIONES AUTOMATICAS AHORA: %s" % exprs)

	# ---- volante: izquierda, recto, derecha; manos siguen el aro
	var danos = camioneta.get_node("DanosCamioneta")
	var vol: Node3D = camioneta.find_child("Volante", true, false)
	var mv = c.esqueleto.get_node("ManosVolante")
	_escribir("RADIO AGARRE %.3f" % mv.radio)
	var camara_cab: Camera3D = trip._camaras.get(1)
	var giros := {"izquierda": -0.4, "recto": 0.0, "derecha": 0.4}
	# para ver bien al conductor: sin vidrios ni compañeros
	for n in camioneta.find_children("*", "MeshInstance3D", true, false):
		var nm := String(n.name)
		if "Parabrisas" in nm or "Vidrio" in nm or "Ventana" in nm or "grieta" in nm.to_lower():
			n.visible = false
	trip.personajes[2].visible = false
	trip.personajes[3].visible = false
	var k := 3
	for nombre in giros:
		camioneta.input_volante = giros[nombre]
		await _esperar(0.5)
		var sk: Skeleton3D = c.esqueleto
		var dist := []
		for lado in ["L", "R"]:
			var m := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Mano_" + lado)).origin
			var al_centro := m - vol.global_position
			var eje: Vector3 = vol.global_basis.y.normalized()
			var en_plano := al_centro - eje * al_centro.dot(eje)
			dist.append("%s: radio %.3f fuera_plano %.3f" % [lado, en_plano.length(), al_centro.dot(eje)])
		_escribir("VOLANTE %s (giro %.0f°): %s" % [nombre, rad_to_deg(giros[nombre] * danos.giro_visual_volante), dist])
		# vista lateral desde la puerta del copiloto hacia el conductor
		await _foto("e0%d_volante_%s" % [k, nombre], camioneta.to_global(Vector3(0.25, 2.05, 1.9)), camioneta.to_global(Vector3(0.5, 1.35, -0.05)), 40.0)
		k += 1
	camioneta.input_volante = 0.4
	c.set_local_first_person(true)
	camara_cab.current = true
	await _esperar(0.4)
	await _guardar("e06_primera_persona_volante")
	camioneta.input_volante = 0.0
	await _esperar(0.4)
	await _guardar("e07_primera_persona_recto")
	camioneta.input_volante = -0.15
	await _esperar(0.4)
	await _guardar("e08_primera_persona_poco_izq")
	_escribir("PRUEBA TERMINADA")
	_log.close()
	await _esperar(0.3)
	get_tree().quit()

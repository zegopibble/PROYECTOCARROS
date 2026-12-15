extends Node
## Prueba automática de la tripulación en pista_prueba y de la boca que habla (no es parte del juego).
## Escribe pruebas/capturas/reporte_voz.txt y capturas v01..v06.

const PISTA := preload("res://escenas/pista_prueba.tscn")
const PERSONAJE := preload("res://personajes/PersonajeBase.tscn")

var camioneta
var trip
var cam: Camera3D
var _log: FileAccess


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://pruebas/capturas"))
	_log = FileAccess.open("res://pruebas/capturas/reporte_voz.txt", FileAccess.WRITE)
	var pista: Node3D = PISTA.instantiate()
	add_child(pista)
	camioneta = pista.get_node("Camioneta")
	# las pruebas necesitan ver por los ojos del conductor (en el juego real va a oscuras)
	if camioneta.get_node_or_null("Tripulacion"):
		camioneta.get_node("Tripulacion").conductor_a_oscuras = false
	camioneta.controles_locales = false
	camioneta.freeze = true
	trip = camioneta.get_node_or_null("Tripulacion")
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
	_escribir("TRIPULACION: %s" % (trip != null))
	await _esperar(1.2)
	for rol in trip.personajes:
		var p = trip.personajes[rol]
		_escribir("ASIENTO %s -> %s anim=%s formas=%s" % [rol, p.name, p.animador.current_animation,
			str(p._formas.keys().map(func(k): return "%s:%d" % [k, p._formas[k].size()]))])
	# ¿alguna animación trae pistas de blend shape que pisarían la boca?
	var c = trip.personajes[1]
	var pistas_forma := 0
	for a in c.animador.get_animation_list():
		var an: Animation = c.animador.get_animation(a)
		for t in an.get_track_count():
			if an.track_get_type(t) == Animation.TYPE_BLEND_SHAPE:
				pistas_forma += 1
	_escribir("PISTAS BLEND SHAPE EN ANIMACIONES: %d" % pistas_forma)

	# cámaras de cabina en los ojos + primera persona
	for rol in trip._camaras:
		var cm: Camera3D = trip._camaras[rol]
		_escribir("CAMARA %s en %s (ojo %s)" % [cm.name, camioneta.to_local(cm.global_position), trip._ojo_reposo[rol]])
	var danos = camioneta.get_node("DanosCamioneta")
	var nombres := ["v01_cabina_conductor", "v02_cabina_pedales", "v03_cabina_mapa"]
	for i in 3:
		danos.siguiente_camara()
		await _esperar(0.3)
		var fp := []
		for rol in trip.personajes:
			fp.append(trip.personajes[rol].primera_persona_local)
		_escribir("CAMARA ACTIVA %s  primera persona %s" % [get_viewport().get_camera_3d().name, fp])
		await _guardar(nombres[i])
	danos.siguiente_camara()   # vuelve a la de seguimiento

	# boca: tres personajes en fila (cerrada, abierta, ancha) y el del mapa con cinta hablando
	var fila := []
	var base: Vector3 = camioneta.to_global(Vector3(0, 0, 4.0))
	for i in 4:
		var p = PERSONAJE.instantiate()
		camioneta.get_parent().add_child(p)
		p.global_position = base + camioneta.global_basis.x * (0.93 - i * 0.62)
		p.rotation.y = camioneta.rotation.y
		p.animar_por_rol = false
		if i == 3:
			p.set_rol_por_nombre("MAPA")
		p.reproducir("Idle_Sentado", 0.0)
		fila.append(p)
	await _esperar(0.3)
	fila[0].set_volumen_voz(0.0)
	fila[1].set_volumen_voz(1.0)
	fila[2].set_volumen_voz(1.0)
	fila[2]._tono_obj = 1.0
	fila[3].set_volumen_voz(1.0)
	fila[1]._tono_obj = 0.0
	for p in fila:
		p.animador.pause()
	await _esperar(0.5)
	var ojo_cam: Vector3 = base + Vector3(0, 0.62, 0) + camioneta.global_basis.z * 2.3
	await _foto("v04_bocas_cerrada_abierta_ancha_cinta", ojo_cam, base + Vector3(0, 0.62, 0), 34.0)
	for i in 4:
		var f = fila[i]
		var valores := []
		for k in f._formas:
			for par in f._formas[k]:
				valores.append("%s=%.2f" % [k, par[0].get_blend_shape_value(par[1])])
		_escribir("FILA %d: %s" % [i, valores])
	var cara: Vector3 = fila[1].sockets["Socket_Cara"].global_position
	await _foto("v05_boca_abierta_cerca", cara + camioneta.global_basis.z * 0.55, cara + Vector3(0, -0.05, 0), 30.0)

	# parloteo: varias muestras de la apertura en el tiempo
	var p0 = trip.personajes[1]
	p0.parlotear(2.0)
	var muestras := []
	for i in 12:
		await _esperar(0.08)
		muestras.append("%.2f" % p0._voz_env)
	_escribir("PARLOTEO conductor (apertura en el tiempo): %s  hablando=%s" % [muestras, p0.hablando])
	await _esperar(2.3)
	_escribir("DESPUES DE PARLOTEAR: apertura %.2f hablando=%s" % [p0._voz_env, p0.hablando])

	# micrófono: solo verifica que se crea el bus con el analizador (sin depender de que alguien hable)
	p0.usar_microfono(true)
	await _esperar(0.5)
	_escribir("MICROFONO: playing=%s bus=%s analizador=%s enable_input=%s" % [p0.usando_microfono(), p0._bus_voz,
		p0._analizador != null, ProjectSettings.get_setting("audio/driver/enable_input")])
	p0.usar_microfono(false)

	# exterior con la tripulación sentada hablando
	for rol in trip.personajes:
		trip.personajes[rol].parlotear(3.0)
	await _esperar(0.4)
	await _foto("v06_tripulacion_hablando", camioneta.to_global(Vector3(1.0, 2.2, 3.2)), camioneta.to_global(Vector3(0, 1.3, -0.2)))
	_escribir("PRUEBA TERMINADA")
	_log.close()
	await _esperar(0.3)
	get_tree().quit()

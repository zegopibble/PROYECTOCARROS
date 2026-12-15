extends Node
## Prueba automática del personaje base + skin_mapache (no es parte del juego).
## Sienta 3 mapaches en la camioneta con su rol, toma capturas (exterior, 1ª persona,
## accesorios de cerca, cambio de skin) y escribe pruebas/capturas/reporte_personaje.txt.

const PISTA := preload("res://escenas/pista_prueba.tscn")
const PERSONAJE := preload("res://personajes/PersonajeBase.tscn")
const SkinDataScript := preload("res://scripts/personajes/skin_data.gd")

## Asientos en coordenadas de la camioneta (origen del personaje = piso bajo el asiento).
const ASIENTOS := {
	"CONDUCTOR": Vector3(0.5, 0.70, -0.20),
	"PEDALES": Vector3(0.0, 0.59, 0.02),
	"MAPA": Vector3(-0.5, 0.70, -0.20),
}

var camioneta
var cam: Camera3D
var tripulacion := {}
var _log: FileAccess


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://pruebas/capturas"))
	_log = FileAccess.open("res://pruebas/capturas/reporte_personaje.txt", FileAccess.WRITE)
	var pista: Node3D = PISTA.instantiate()
	add_child(pista)
	camioneta = pista.get_node("Camioneta")
	# las pruebas necesitan ver por los ojos del conductor (en el juego real va a oscuras)
	if camioneta.get_node_or_null("Tripulacion"):
		camioneta.get_node("Tripulacion").conductor_a_oscuras = false
	camioneta.controles_locales = false
	camioneta.freeze = true
	# esta prueba sienta a sus propios personajes: quita la tripulación automática
	var trip: Node = camioneta.get_node_or_null("Tripulacion")
	if trip:
		trip.free()
	cam = Camera3D.new()
	cam.fov = 50
	pista.add_child(cam)
	for rol in ASIENTOS:
		var p: Node3D = PERSONAJE.instantiate()
		p.name = "Mapache_" + rol
		camioneta.add_child(p)
		p.position = ASIENTOS[rol]
		p.set_rol_por_nombre(rol)
		tripulacion[rol] = p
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


func _correr() -> void:
	await _esperar(1.5)
	var c = tripulacion["CONDUCTOR"]
	_escribir("ANIMACIONES: " + str(c.animador.get_animation_list() if c.animador else []))
	_escribir("MALLAS: " + str(c.mallas.keys()))
	var visibles := []
	for n in c.mallas:
		if c.mallas[n].visible:
			visibles.append(n)
	_escribir("VISIBLES (conductor): " + str(visibles))
	for s in c.sockets:
		_escribir("SOCKET %s -> padre %s (%s)" % [s, c.sockets[s].get_parent().name, c.sockets[s].get_parent().get_class()])
	_escribir("ANIM ACTUAL: conductor=%s pedales=%s mapa=%s" % [c.animador.current_animation,
		tripulacion["PEDALES"].animador.current_animation, tripulacion["MAPA"].animador.current_animation])

	# exterior: los tres sentados
	await _foto("p01_tripulacion_frente", Vector3(1.2, 2.3, 3.4), Vector3(0, 1.3, -0.2))
	await _foto("p02_tripulacion_lado", Vector3(-2.6, 1.7, -0.1), Vector3(0, 1.2, -0.15))
	await _foto("p03_desde_atras", Vector3(0.3, 2.3, -2.6), Vector3(0, 1.3, 0.0))

	# primera persona del conductor: cabeza oculta, manos de mapache al volante
	c.set_local_first_person(true)
	var ojo: Vector3 = camioneta.to_local(c.sockets["Socket_Cara"].global_position) + Vector3(0, 0.07, -0.2)
	await _foto("p04_primera_persona_conductor", ojo, ojo + Vector3(0, -0.45, 1.0), 88.0)
	c.set_local_first_person(false)

	# fila de personajes afuera, sentados en bancos: sin rol, conductor, pedales, mapa y skin de mono
	var fila := []
	var roles := ["NINGUNO", "CONDUCTOR", "PEDALES", "MAPA", "MONO"]
	for i in roles.size():
		var p: Node3D = PERSONAJE.instantiate()
		camioneta.get_parent().add_child(p)
		var base: Vector3 = camioneta.to_global(Vector3(-2.4 + i * 1.2, 0.0, 4.5))
		p.global_position = base
		p.rotation.y = camioneta.rotation.y   # mira hacia +Z, hacia la cámara
		p.animar_por_rol = false
		var banco := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.36, 0.30, 0.30)
		var mb := StandardMaterial3D.new()
		mb.albedo_color = Color(0.55, 0.38, 0.2)
		bm.material = mb
		banco.mesh = bm
		camioneta.get_parent().add_child(banco)
		banco.global_position = base + Vector3(0, 0.15, 0)
		if roles[i] == "MONO":
			var mono = SkinDataScript.new()
			mono.colores = {"Skin_Primario": Color(0.45, 0.28, 0.15), "Skin_Secundario": Color(0.85, 0.7, 0.55),
				"Skin_Hocico": Color(0.9, 0.78, 0.62), "Skin_Antifaz": Color(0.85, 0.7, 0.55), "Skin_Patas": Color(0.35, 0.2, 0.1),
				"Skin_Nariz": Color(0.15, 0.08, 0.05), "Skin_Oreja_Interior": Color(0.95, 0.75, 0.65),
				"Ojo_Blanco": Color(0.98, 0.98, 0.98), "Ojo_Pupila": Color(0.03, 0.03, 0.04)}
			mono.ranuras_peludas = PackedStringArray(["Skin_Primario", "Skin_Patas"])
			mono.mallas_visibles = PackedStringArray(["Orejas_Mono"])
			mono.mallas_ocultas = PackedStringArray(["Orejas_Mapache", "Cola_Mapache"])
			p.aplicar_skin(mono)
			var gorro := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.07
			cm.bottom_radius = 0.15
			cm.height = 0.13
			var mg := StandardMaterial3D.new()
			mg.albedo_color = Color(0.9, 0.2, 0.2)
			cm.material = mg
			gorro.mesh = cm
			var ok = p.equipar_nodo("Socket_Sombrero", gorro)
			_escribir("GORRO EQUIPADO: %s" % (ok != null))
		else:
			p.set_rol_por_nombre(roles[i])
		p.reproducir("Idle_Sentado")
		fila.append(p)
	await _esperar(0.4)
	await _foto("p05_fila_frente", Vector3(0.0, 1.25, 7.6), Vector3(0.0, 0.75, 4.5), 48.0)
	await _foto("p05b_fila_detalle_roles", Vector3(-0.6, 1.0, 6.2), Vector3(-0.6, 0.85, 4.5), 40.0)
	for p in fila:
		p.rotation.y = camioneta.rotation.y + PI
	await _esperar(0.2)
	await _foto("p06_fila_espalda_colas", Vector3(0.0, 1.3, 2.4), Vector3(0.0, 0.6, 4.5), 48.0)

	# pánico (reacción de choque) de los tres
	for rol in tripulacion:
		tripulacion[rol].panico(3.0)
	await _esperar(0.6)
	await _foto("p07_panico", Vector3(1.2, 2.3, 3.4), Vector3(0, 1.3, -0.2))
	_escribir("PRUEBA TERMINADA")
	_log.close()
	await _esperar(0.3)
	get_tree().quit()

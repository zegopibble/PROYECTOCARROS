extends Node
## Prueba de los ajustes de cabina/exterior/controles (no es parte del juego).
## Capturas y reporte en res://pruebas/capturas/ (prefijo "j").

const PISTA := preload("res://escenas/pista_prueba.tscn")

var pista: Node3D
var camioneta
var danos
var trip
var hud
var cam_foto: Camera3D
var _log: FileAccess


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://pruebas/capturas"))
	_log = FileAccess.open("res://pruebas/capturas/reporte_ajustes.txt", FileAccess.WRITE)
	pista = PISTA.instantiate()
	add_child(pista)
	camioneta = pista.get_node("Camioneta")
	camioneta.controles_locales = false
	danos = camioneta.get_node("DanosCamioneta")
	trip = camioneta.get_node("Tripulacion")
	hud = pista.get_node_or_null("HUDPruebas")
	cam_foto = Camera3D.new()
	cam_foto.fov = 50
	pista.add_child(cam_foto)
	_correr.call_deferred()


func _escribir(t: String) -> void:
	print(t)
	_log.store_line(t)
	_log.flush()


func _capturar(nombre: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://pruebas/capturas/%s.png" % nombre))
	_escribir("CAPTURA " + nombre)


func _foto(nombre: String, desde: Vector3, mira: Vector3) -> void:
	cam_foto.global_position = camioneta.to_global(desde)
	cam_foto.look_at(camioneta.to_global(mira), Vector3.UP)
	cam_foto.current = true
	await _capturar(nombre)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _mirar(rol: int, yaw_g: float, pitch_g: float) -> void:
	trip.ver_como(rol)
	await get_tree().process_frame
	await get_tree().process_frame
	trip._yaw = deg_to_rad(yaw_g)
	trip._pitch = deg_to_rad(pitch_g)


func _correr() -> void:
	await _esperar(2.5)
	# --- ruedas: ¿pisan el suelo?
	for k in ["DI", "DD", "TI", "TD"]:
		var w: VehicleWheel3D = camioneta.get_node("Rueda_" + k)
		var malla: Node3D = w.get_child(0)
		_escribir("RUEDA %s contacto=%s centro_y=%.3f nodo_rueda_y=%.3f punto_contacto_y=%.3f radio=%.2f compresion=%.3f" % [k, w.is_in_contact(),
			malla.global_position.y, w.global_position.y, w.get_contact_point().y, w.wheel_radius, w.get_suspension_compression() if w.has_method("get_suspension_compression") else -1.0])
	await _foto("j01_ruedas_suelo_lado", Vector3(4.2, 0.35, 0.2), Vector3(0, 0.45, 0.2))
	await _foto("j02_salpicadera_estribo", Vector3(2.6, 1.3, 2.4), Vector3(0.6, 0.8, 0.8))
	await _foto("j03_estribo_abajo", Vector3(2.2, 0.25, -0.1), Vector3(0.9, 0.5, -0.1))
	# --- cámaras de cabina
	await _mirar(2, 0, 0)
	await _capturar("j04_pedales_frente")
	await _mirar(2, 0, -45)
	await _capturar("j05_pedales_mira_abajo")
	camioneta.input_pedales = 1.0
	await _esperar(0.3)
	await _capturar("j06_pedales_pisa_acelerador")
	camioneta.input_pedales = 0.0
	await _mirar(1, 0, 0)
	trip.conductor_a_oscuras = true
	await _capturar("j07_conductor_a_oscuras")
	trip.alternar_ciego()
	await _capturar("j08_conductor_debug_ve")
	await _mirar(3, 0, 0)
	await _capturar("j09_mapa_frente")
	await _mirar(3, 0, 25)
	await _capturar("j10_mapa_mira_arriba_bocina")
	await _mirar(1, -40, -10)
	await _capturar("j11_conductor_mira_tablero_derecho")
	# --- señal G
	_escribir("SENAL antes: visible=%s" % danos.n_palanca.visible)
	danos.mostrar_senal()
	await _esperar(0.45)
	_escribir("SENAL alzada: visible=%s" % danos.n_palanca.visible)
	await _foto("j12_senal_afuera", Vector3(-4.0, 2.2, 1.5), Vector3(-0.8, 1.6, 0.0))
	await _mirar(2, -20, 0)
	await _capturar("j13_senal_desde_pedales_hud")
	await _esperar(2.2)
	_escribir("SENAL despues: alzada=%s visible=%s" % [danos.senal_alzada, danos.n_palanca.visible])
	await _capturar("j14_sin_senal")
	# --- manejo W / S (frenar y reversa)
	camioneta.input_pedales = 1.0
	await _esperar(2.5)
	_escribir("W 2.5s: %.1f km/h sentido=%s" % [camioneta.obtener_velocidad_kmh(), camioneta.obtener_nombre_marcha()])
	camioneta.input_pedales = -1.0
	await _esperar(1.0)
	_escribir("S 1.0s: %.1f km/h sentido=%s" % [camioneta.obtener_velocidad_kmh(), camioneta.obtener_nombre_marcha()])
	await _esperar(3.0)
	_escribir("S 4.0s: %.1f km/h sentido=%s" % [camioneta.obtener_velocidad_kmh(), camioneta.obtener_nombre_marcha()])
	camioneta.input_pedales = 1.0
	await _esperar(1.5)
	_escribir("W otra vez 1.5s: %.1f km/h sentido=%s" % [camioneta.obtener_velocidad_kmh(), camioneta.obtener_nombre_marcha()])
	camioneta.input_pedales = 0.0
	# --- HUD
	camioneta.get_node("Camara").current = true
	await _capturar("j15_hud_con_ayuda")
	if hud:
		hud._poner_ayuda(false)
	await _capturar("j16_hud_sin_ayuda")
	_escribir("PRUEBA TERMINADA")
	get_tree().quit()

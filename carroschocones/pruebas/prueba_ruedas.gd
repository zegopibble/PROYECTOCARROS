extends Node
## Prueba de ruedas (no es parte del juego): deja caer la camioneta, la hace rebotar y mide que
## las llantas no atraviesen las salpicaderas ni se hundan en el piso. Capturas "r*.png".

const PISTA := preload("res://escenas/pista_prueba.tscn")

var pista: Node3D
var camioneta
var danos
var cam_foto: Camera3D
var _log: FileAccess
var _midiendo := false
var _subida_max := -1.0      # cuánto subió la llanta respecto a su lugar del modelo (m)
var _hundida_max := -1.0     # cuánto se metió la llanta en el piso (m)
var _flota_max := -1.0       # separación llanta-piso estando en contacto (m)


func _ready() -> void:
	process_priority = 1000   # medir después de que DanosCamioneta acomoda las llantas
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://pruebas/capturas"))
	_log = FileAccess.open("res://pruebas/capturas/reporte_ruedas.txt", FileAccess.WRITE)
	pista = PISTA.instantiate()
	add_child(pista)
	camioneta = pista.get_node("Camioneta")
	camioneta.controles_locales = false
	danos = camioneta.get_node("DanosCamioneta")
	cam_foto = Camera3D.new()
	cam_foto.fov = 45
	pista.add_child(cam_foto)
	_correr.call_deferred()


func _escribir(t: String) -> void:
	print(t)
	_log.store_line(t)
	_log.flush()


func _process(_d: float) -> void:
	if not _midiendo:
		return
	for k in danos.ruedas:
		var w: VehicleWheel3D = danos.ruedas[k]
		var malla: Node3D = danos._datos_rueda[k]["malla"]
		var reposo: Vector3 = danos._datos_rueda[k]["pos"]
		var local: Vector3 = camioneta.to_local(malla.global_position)
		_subida_max = maxf(_subida_max, local.y - reposo.y)
		if w.is_in_contact():
			var base: float = malla.global_position.y - danos.radio_visual_llanta - w.get_contact_point().y
			_hundida_max = maxf(_hundida_max, -base)
			_flota_max = maxf(_flota_max, base)


func _capturar(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://pruebas/capturas/%s.png" % nombre))
	_escribir("CAPTURA " + nombre)


func _poner_foto(desde: Vector3, mira: Vector3) -> void:
	cam_foto.global_position = camioneta.to_global(desde)
	cam_foto.look_at(camioneta.to_global(mira), Vector3.UP)
	cam_foto.current = true


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _reporte(etiqueta: String) -> void:
	_escribir("%s | subida_max_llanta=%.3f (límite %.2f, holgura salpicadera ~0.08) | hundida_max=%.3f | flota_max=%.3f | carroceria_y=%.3f" % [
		etiqueta, _subida_max, danos.subida_max_llanta, _hundida_max, _flota_max, camioneta.global_position.y])
	_subida_max = -1.0
	_hundida_max = -1.0
	_flota_max = -1.0


func _correr() -> void:
	# 1) caída desde 1.2 m
	var t: Transform3D = camioneta.global_transform
	t.origin.y += 1.2
	PhysicsServer3D.body_set_state(camioneta.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	_midiendo = true
	_poner_foto(Vector3(4.6, 0.6, 1.6), Vector3(0, 0.6, 1.6))
	await _esperar(0.55)
	await _capturar("r01_aterrizando_trasera")
	await _esperar(2.5)
	_reporte("CAIDA 1.2 m")
	_poner_foto(Vector3(4.6, 0.6, 0.0), Vector3(0, 0.6, 0.0))
	await _capturar("r02_en_reposo_lado")
	_poner_foto(Vector3(2.4, 0.9, -2.6), Vector3(0.9, 0.55, -1.6))
	await _capturar("r03_reposo_trasera_cerca")
	_poner_foto(Vector3(2.4, 0.9, 2.6), Vector3(0.9, 0.55, 1.5))
	await _capturar("r04_reposo_delantera_cerca")
	# 2) acelerar y frenar en seco (cabeceo) + girando
	camioneta.input_pedales = 1.0
	camioneta.input_volante = 0.25
	await _esperar(2.5)
	camioneta.input_pedales = -1.0
	await _esperar(0.25)
	_poner_foto(Vector3(3.8, 0.7, 2.5), Vector3(0, 0.6, 1.4))
	await _capturar("r05_frenon_delantera")
	await _esperar(1.0)
	camioneta.input_pedales = 0.0
	camioneta.input_volante = 0.0
	_reporte("ACELERAR + FRENON + GIRO")
	# 3) caída más fuerte
	t = camioneta.global_transform
	t.origin.y += 2.0
	PhysicsServer3D.body_set_state(camioneta.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	PhysicsServer3D.body_set_state(camioneta.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	await _esperar(3.0)
	_reporte("CAIDA 2 m")
	_escribir("PRUEBA TERMINADA")
	get_tree().quit()

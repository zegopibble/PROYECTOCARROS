extends Node3D
## Tripulación de la camioneta: sienta a los 3 personajes en sus asientos (conductor, pedales, mapa),
## pone las cámaras de cabina en sus ojos y activa la primera persona del que está mirando.
## Va como hijo de la camioneta (camioneta.tscn -> "Tripulacion").
##
## Teclas de prueba (se registran solas):
##   T (mantener) = el jugador local habla  ·  M = micrófono on/off  ·  J = cambiar de jugador local

const PERSONAJE := preload("res://personajes/PersonajeBase.tscn")
const ManosVolanteScript := preload("res://scripts/personajes/manos_volante.gd")
const PiesPedalesScript := preload("res://scripts/personajes/pies_pedales.gd")

signal personajes_listos

## Rol de cada asiento (mismos valores que CharacterSkinController.Rol).
enum Rol { NINGUNO, CONDUCTOR, PEDALES, MAPA }

## Origen del personaje (piso bajo el asiento) en coordenadas de la camioneta.
const ASIENTOS := {
	Rol.CONDUCTOR: Vector3(0.5, 0.70, -0.20),
	Rol.PEDALES: Vector3(0.0, 0.59, 0.13),   # adelantado para alcanzar los pedales con los pies
	Rol.MAPA: Vector3(-0.5, 0.70, -0.20),
}
const CAMARA_DE_ROL := {Rol.CONDUCTOR: "CAM_Conductor", Rol.PEDALES: "CAM_Pedales", Rol.MAPA: "CAM_Mapa"}
const NOMBRE_ROL := {Rol.CONDUCTOR: "CONDUCTOR", Rol.PEDALES: "PEDALES", Rol.MAPA: "MAPA"}

@export var crear_personajes := true
## Qué asiento controla este jugador (su micrófono / tecla de hablar mueve esa boca).
@export var jugador_local: Rol = Rol.CONDUCTOR
## Skin opcional por rol (si no, cada uno usa la de PersonajeBase.tscn: skin_mapache).
@export var skin_conductor: Resource
@export var skin_pedales: Resource
@export var skin_mapa: Resource
## Las manos del conductor siguen el volante cuando gira.
@export var manos_en_volante := true
## Los pies del de pedales van sobre los pedales (y bajan cuando se pisan).
@export var pies_en_pedales := true
@export_group("Cámaras de cabina")
## Las cámaras CAM_Conductor/Pedales/Mapa se mueven a los ojos de cada personaje.
@export var camaras_en_los_ojos := true
## Ajuste fino desde los ojos (x = derecha, y = arriba, z = hacia atrás), en metros.
## (La cabeza es enorme: un poco arriba y atrás de los ojos se ve mejor el volante, las manos y el camino.)
@export var ajuste_camara := Vector3(0.0, 0.07, 0.16)
## Inclinación hacia abajo de cada cámara (grados): conductor, pedales, mapa.
@export var inclinacion_conductor := 12.0
@export var inclinacion_pedales := 22.0
@export var inclinacion_mapa := 16.0
## Cuánto sigue la cámara el movimiento de la cabeza de la animación (0 = fija, 1 = pegada).
@export_range(0.0, 1.0) var seguir_cabeza := 0.35
@export_group("Reacciones")
## Profundidad de abolladura (m) a partir de la cual la tripulación entra en pánico.
@export var abolladura_para_panico := 0.05
@export var segundos_panico := 1.4
@export_group("Teclas de prueba")
@export var teclas_de_prueba := true

var camioneta: Node3D
var danos: Node
var personajes := {}   # Rol -> CharacterSkinController
var _camaras := {}     # Rol -> Camera3D
var _ojo_reposo := {}  # Rol -> Vector3 (ojos en coordenadas de la camioneta, ya sentado)
var _cam_base := {}    # Rol -> Vector3 (posición de la cámara en coordenadas de la camioneta)
var _ultimo_panico := -10.0
var _listo := false


func _ready() -> void:
	camioneta = get_parent() as Node3D
	danos = camioneta.get_node_or_null("DanosCamioneta")
	if teclas_de_prueba:
		_registrar_teclas()
	if crear_personajes:
		for rol in ASIENTOS:
			_crear(rol)
	if danos:
		if danos.has_signal("camara_cambiada"):
			danos.camara_cambiada.connect(_on_camara_cambiada)
		if danos.has_signal("abollado"):
			danos.abollado.connect(_on_abollado)
	# esperar a que las animaciones sienten a los personajes antes de medir dónde quedan los ojos
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	if camaras_en_los_ojos:
		_colocar_camaras()
	_listo = true
	personajes_listos.emit()


func _crear(rol: Rol) -> void:
	var p = PERSONAJE.instantiate()
	p.name = "Personaje_" + NOMBRE_ROL[rol].capitalize()
	var s: Resource = [null, skin_conductor, skin_pedales, skin_mapa][rol]
	if s:
		p.skin = s
	add_child(p)
	p.position = ASIENTOS[rol]
	p.set_rol(rol)
	personajes[rol] = p
	if rol == Rol.CONDUCTOR and manos_en_volante:
		var vol := camioneta.find_child("Volante", true, false) as Node3D
		if vol:
			var mv = ManosVolanteScript.new()
			mv.name = "ManosVolante"
			mv.volante = vol
			mv.camioneta = camioneta
			mv.danos = danos
			p.esqueleto.add_child(mv)
	if rol == Rol.PEDALES and pies_en_pedales:
		var freno := camioneta.find_child("Pedal_Freno", true, false) as Node3D
		var acel := camioneta.find_child("Pedal_Acelerador", true, false) as Node3D
		if freno and acel:
			var pp = PiesPedalesScript.new()
			pp.name = "PiesPedales"
			pp.pedal_izquierdo = freno
			pp.pedal_derecho = acel
			p.esqueleto.add_child(pp)


## Personaje sentado en un asiento (o null).
func personaje(rol: Rol):
	return personajes.get(rol)


func personaje_local():
	return personajes.get(jugador_local)


# ================================================================= cámaras en los ojos
func _colocar_camaras() -> void:
	for rol in personajes:
		var cam := camioneta.find_child(CAMARA_DE_ROL[rol], true, false) as Camera3D
		var p = personajes[rol]
		if cam == null or not p.sockets.has("Socket_Cara"):
			continue
		var ojo: Vector3 = camioneta.to_local((p.sockets["Socket_Cara"] as Node3D).global_position)
		_camaras[rol] = cam
		_ojo_reposo[rol] = ojo
		_cam_base[rol] = ojo + Vector3(-ajuste_camara.x, ajuste_camara.y, -ajuste_camara.z)
		var incl: float = [0.0, inclinacion_conductor, inclinacion_pedales, inclinacion_mapa][rol]
		# mira hacia el frente de la camioneta (+Z) un poco hacia abajo
		cam.global_basis = camioneta.global_basis * Basis.from_euler(Vector3(deg_to_rad(-incl), PI, 0.0))
		cam.global_position = camioneta.to_global(_cam_base[rol])
		cam.near = 0.02


var _camara_vista: Camera3D


func _process(_delta: float) -> void:
	if not _listo:
		return
	# primera persona solo para el personaje cuya cámara se está usando de verdad
	# (si cambias a la cámara libre o a la de seguimiento, todos vuelven a tener cabeza)
	var vista := get_viewport().get_camera_3d()
	if vista != _camara_vista:
		_camara_vista = vista
		for rol in personajes:
			personajes[rol].set_local_first_person(vista != null and vista == _camaras.get(rol))
	if seguir_cabeza <= 0.0:
		return
	for rol in _camaras:
		var cam: Camera3D = _camaras[rol]
		if not cam.current:
			continue
		var p = personajes[rol]
		var ojo: Vector3 = camioneta.to_local((p.sockets["Socket_Cara"] as Node3D).global_position)
		cam.global_position = camioneta.to_global(_cam_base[rol] + (ojo - _ojo_reposo[rol]) * seguir_cabeza)


func _on_camara_cambiada(_nombre: String) -> void:
	# la primera persona se decide en _process según la cámara que se está viendo
	_camara_vista = null


# ================================================================= reacciones
func _on_abollado(_nombre: String, profundidad: float, _vertices: int, _punto: Vector3) -> void:
	var ahora := Time.get_ticks_msec() / 1000.0
	if profundidad < abolladura_para_panico or ahora - _ultimo_panico < segundos_panico:
		return
	_ultimo_panico = ahora
	for rol in personajes:
		personajes[rol].panico(segundos_panico)


# ================================================================= voz (teclas de prueba)
func _registrar_teclas() -> void:
	for par in [["hablar", KEY_T], ["microfono", KEY_M], ["cambiar_jugador", KEY_J]]:
		if not InputMap.has_action(par[0]):
			InputMap.add_action(par[0])
			var ev := InputEventKey.new()
			ev.physical_keycode = par[1]
			InputMap.action_add_event(par[0], ev)


func _unhandled_input(event: InputEvent) -> void:
	if not teclas_de_prueba or not _listo or event.is_echo():
		return
	var p = personaje_local()
	if p == null:
		return
	if event.is_action_pressed("hablar"):
		p.parlotear()
	elif event.is_action_released("hablar"):
		p.parlotear_detener()
	elif event.is_action_pressed("microfono"):
		p.usar_microfono(not p.usando_microfono())
		print("Micrófono de %s: %s" % [NOMBRE_ROL[jugador_local], "ON" if p.usando_microfono() else "OFF"])
	elif event.is_action_pressed("cambiar_jugador"):
		var con_mic: bool = p.usando_microfono()
		p.parlotear_detener()
		p.usar_microfono(false)
		jugador_local = [Rol.CONDUCTOR, Rol.PEDALES, Rol.MAPA][(jugador_local) % 3] as Rol
		var nuevo = personaje_local()
		if con_mic:
			nuevo.usar_microfono(true)
		print("Jugador local: " + NOMBRE_ROL[jugador_local])

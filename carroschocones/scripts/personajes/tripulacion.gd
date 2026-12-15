extends Node3D
## Tripulación de la camioneta: sienta a los 3 personajes en sus asientos (conductor, pedales, mapa),
## pone las cámaras de cabina en sus ojos y activa la primera persona del que está mirando.
## Va como hijo de la camioneta (camioneta.tscn -> "Tripulacion").
##
## Teclas de prueba (se registran solas):
##   T (mantener) = el jugador local habla  ·  M = micrófono on/off  ·  J = cambiar de jugador local
##   1 / 2 / 3 = ver en primera persona como conductor / pedales / mapa
##   B = (debug) quitar / poner la pantalla negra del conductor ciego
##   Mouse = mover la cabeza en primera persona (Esc suelta el mouse, clic lo vuelve a tomar)

const PERSONAJE := preload("res://personajes/PersonajeBase.tscn")
const ManosVolanteScript := preload("res://scripts/personajes/manos_volante.gd")
const PiesPedalesScript := preload("res://scripts/personajes/pies_pedales.gd")

signal personajes_listos

## Rol de cada asiento (mismos valores que CharacterSkinController.Rol).
enum Rol { NINGUNO, CONDUCTOR, PEDALES, MAPA }

## Origen del personaje (piso bajo el asiento) en coordenadas de la camioneta.
const ASIENTOS := {
	Rol.CONDUCTOR: Vector3(0.5, 0.70, -0.20),
	Rol.PEDALES: Vector3(0.0, 0.59, -0.05),   # casi en línea con los otros: sin chocar con las manos del conductor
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
## (A la altura de los ojos, apenas atrás, para que los tres se vean del mismo tamaño.)
@export var ajuste_camara := Vector3(0.0, 0.02, 0.05)
## Inclinación hacia abajo de cada cámara (grados): conductor, pedales, mapa.
@export var inclinacion_conductor := 8.0
@export var inclinacion_pedales := 9.0
@export var inclinacion_mapa := 5.0
## El de pedales se sienta más bajo y en medio: su cámara va a esta altura fija (coordenadas de la
## camioneta) para ver el parabrisas por encima del tablero; mirando abajo ve los dos pedales.
@export var altura_camara_pedales := 1.62
## Ajuste extra de la cámara de pedales (x = derecha, z = hacia atrás), en metros.
@export var ajuste_pedales := Vector3(0.0, 0.0, 0.08)
@export_group("Conductor ciego")
## Modo de juego real: el conductor no ve nada (pantalla negra). B lo apaga para probar.
@export var conductor_a_oscuras := true
## Cuánto sigue la cámara el movimiento de la cabeza de la animación (0 = fija, 1 = pegada).
@export_range(0.0, 1.0) var seguir_cabeza := 0.35
@export_group("Mirar con el mouse")
@export var mirar_con_mouse := true
@export var sensibilidad := 0.0025
## Límites de la mirada (grados): hacia los lados, arriba y abajo.
@export var mirar_lados := 110.0
@export var mirar_arriba := 50.0
@export var mirar_abajo := 60.0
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
var _base_camara := {}   # Rol -> Vector2(inclinación, giro) de la cámara mirando al frente
var _yaw := 0.0
var _pitch := 0.0
var _listo := false


func _ready() -> void:
	camioneta = get_parent() as Node3D
	danos = camioneta.get_node_or_null("DanosCamioneta")
	if teclas_de_prueba:
		_registrar_teclas()
	if crear_personajes:
		for rol in ASIENTOS:
			_crear(rol)
	_crear_capa_ciego()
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
		var ajuste := ajuste_camara + (ajuste_pedales if rol == Rol.PEDALES else Vector3.ZERO)
		_cam_base[rol] = ojo + Vector3(-ajuste.x, ajuste.y, -ajuste.z)
		if rol == Rol.PEDALES:
			_cam_base[rol].y = altura_camara_pedales
		var incl: float = [0.0, inclinacion_conductor, inclinacion_pedales, inclinacion_mapa][rol]
		# mira hacia el frente de la camioneta (+Z) un poco hacia abajo
		_base_camara[rol] = Vector2(deg_to_rad(-incl), PI)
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
		var era_cabina := _camara_vista != null and _camara_vista in _camaras.values()
		_camara_vista = vista
		var rol_vista = _camaras.find_key(vista)
		for rol in personajes:
			personajes[rol].set_local_first_person(vista != null and vista == _camaras.get(rol))
			personajes[rol].set_mirada(0.0, 0.0)
		_yaw = 0.0
		_pitch = 0.0
		if rol_vista != null:
			jugador_local = rol_vista   # quien mira por esos ojos es el jugador local
			if mirar_con_mouse:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif era_cabina and not (vista and vista.name == "CamaraLibre"):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# cámara de cabina: orientación con la mirada del jugador
	var rol_actual = _camaras.find_key(_camara_vista) if _camara_vista else null
	_capa_ciego.visible = conductor_a_oscuras and rol_actual == Rol.CONDUCTOR
	if rol_actual != null:
		var cam: Camera3D = _camaras[rol_actual]
		var base: Vector2 = _base_camara[rol_actual]
		cam.global_basis = camioneta.global_basis * Basis.from_euler(Vector3(base.x + _pitch, base.y + _yaw, 0.0))
		personajes[rol_actual].set_mirada(_yaw, _pitch)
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


# ================================================================= conductor ciego
var _capa_ciego: CanvasLayer


func _crear_capa_ciego() -> void:
	_capa_ciego = CanvasLayer.new()
	_capa_ciego.name = "PantallaCiego"
	_capa_ciego.layer = 0   # debajo del HUD (capa 1)
	var negro := ColorRect.new()
	negro.color = Color.BLACK
	negro.set_anchors_preset(Control.PRESET_FULL_RECT)
	negro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa_ciego.add_child(negro)
	var txt := Label.new()
	txt.text = "Eres el conductor... y no ves nada.\nEscucha a tus compañeros.   (B = ver, solo para pruebas)"
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	txt.set_anchors_preset(Control.PRESET_FULL_RECT)
	txt.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	txt.add_theme_font_size_override("font_size", 18)
	_capa_ciego.add_child(txt)
	_capa_ciego.visible = false
	add_child(_capa_ciego)


func alternar_ciego() -> void:
	conductor_a_oscuras = not conductor_a_oscuras
	print("Pantalla negra del conductor: " + ("ON" if conductor_a_oscuras else "OFF"))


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
	for par in [["hablar", KEY_T], ["microfono", KEY_M], ["cambiar_jugador", KEY_J],
			["ver_conductor", KEY_1], ["ver_pedales", KEY_2], ["ver_mapa", KEY_3], ["ver_ciego", KEY_B]]:
		if not InputMap.has_action(par[0]):
			InputMap.add_action(par[0])
			var ev := InputEventKey.new()
			ev.physical_keycode = par[1]
			InputMap.action_add_event(par[0], ev)


## Pone la cámara en los ojos de ese personaje (primera persona).
func ver_como(rol: Rol) -> void:
	var cam: Camera3D = _camaras.get(rol)
	if cam:
		cam.current = true


func _unhandled_input(event: InputEvent) -> void:
	if not _listo:
		return
	# mirar con el mouse en primera persona
	var en_cabina := _camara_vista != null and _camara_vista in _camaras.values()
	if en_cabina and mirar_con_mouse:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_yaw = clampf(_yaw - event.relative.x * sensibilidad, -deg_to_rad(mirar_lados), deg_to_rad(mirar_lados))
			_pitch = clampf(_pitch - event.relative.y * sensibilidad, -deg_to_rad(mirar_abajo), deg_to_rad(mirar_arriba))
			return
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			return
		if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
	if not teclas_de_prueba or event.is_echo():
		return
	if event.is_action_pressed("ver_conductor"):
		ver_como(Rol.CONDUCTOR)
		return
	if event.is_action_pressed("ver_pedales"):
		ver_como(Rol.PEDALES)
		return
	if event.is_action_pressed("ver_mapa"):
		ver_como(Rol.MAPA)
		return
	if event.is_action_pressed("ver_ciego"):
		alternar_ciego()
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

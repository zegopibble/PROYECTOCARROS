extends Camera3D
## Cámara libre para revisar el coche: orbita a su alrededor con el mouse.
##
##   V ............ activar / desactivar (vuelve a la cámara que estaba antes)
##   mouse ........ girar alrededor del coche
##   rueda ........ acercar / alejar
##   clic derecho . mover el punto al que mira (arrastrando)
##   Esc .......... salir de la cámara libre
##
## Va como hija del coche; usa top_level para no girar con él.

@export var distancia := 8.0
@export var distancia_min := 2.0
@export var distancia_max := 30.0
## Grados que gira por cada píxel de movimiento del mouse.
@export var sensibilidad := 0.25
@export var altura_mirada := 1.2
@export var suavizado := 12.0

var activa := false
var _yaw := 210.0
var _pitch := -15.0
var _distancia_actual := 8.0
var _desplazamiento := Vector3.ZERO
var _anterior: Camera3D
var _arrastrando := false

@onready var _objetivo: Node3D = get_parent()


func _ready() -> void:
	top_level = true
	current = false
	_distancia_actual = distancia
	if not InputMap.has_action("camara_libre"):
		InputMap.add_action("camara_libre")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_V
		InputMap.action_add_event("camara_libre", ev)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camara_libre"):
		alternar()
		get_viewport().set_input_as_handled()
		return
	if not activa:
		return
	var tecla := event as InputEventKey
	var movimiento := event as InputEventMouseMotion
	var boton := event as InputEventMouseButton
	if tecla and tecla.pressed and tecla.keycode == KEY_ESCAPE:
		alternar()
	elif movimiento:
		if _arrastrando:
			# clic derecho: desplaza el punto de mira en el plano de la cámara
			_desplazamiento += (-global_basis.x * movimiento.relative.x + global_basis.y * movimiento.relative.y) \
				* 0.004 * distancia
		else:
			_yaw -= movimiento.relative.x * sensibilidad
			_pitch = clampf(_pitch - movimiento.relative.y * sensibilidad, -85.0, 85.0)
	elif boton:
		if boton.button_index == MOUSE_BUTTON_RIGHT:
			_arrastrando = boton.pressed
		elif boton.pressed:
			match boton.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					distancia = maxf(distancia * 0.9, distancia_min)
				MOUSE_BUTTON_WHEEL_DOWN:
					distancia = minf(distancia * 1.1, distancia_max)
				MOUSE_BUTTON_MIDDLE:
					_desplazamiento = Vector3.ZERO


func alternar() -> void:
	activa = not activa
	if activa:
		_anterior = get_viewport().get_camera_3d()
		# empezar mirando el coche desde donde estaba la cámara anterior
		if _anterior:
			var dir := _anterior.global_position - _punto_mirada()
			if dir.length() > 0.5:
				_yaw = rad_to_deg(atan2(dir.x, dir.z))
				_pitch = clampf(-rad_to_deg(asin(dir.normalized().y)), -85.0, 85.0)
		current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		current = false
		if _anterior and is_instance_valid(_anterior):
			_anterior.current = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_arrastrando = false


func _process(delta: float) -> void:
	# si otra cámara tomó el control (p. ej. tecla C), salir de la cámara libre
	if activa and not current:
		activa = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not activa:
		return
	_distancia_actual = lerpf(_distancia_actual, distancia, 1.0 - exp(-suavizado * delta))
	var rot := Basis(Vector3.UP, deg_to_rad(_yaw)) * Basis(Vector3.RIGHT, deg_to_rad(_pitch))
	var centro := _punto_mirada()
	global_position = centro + rot * Vector3(0, 0, _distancia_actual)
	look_at(centro, Vector3.UP)


func _punto_mirada() -> Vector3:
	return _objetivo.global_position + Vector3.UP * altura_mirada + _desplazamiento

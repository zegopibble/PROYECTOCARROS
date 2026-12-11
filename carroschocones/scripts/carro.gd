extends VehicleBody3D
## Coche principal de "¡Tres Monos al Volante!".
##
## Manejo estilo arcade: acelera rápido, gira con ganas y derrapa un poco.
## La lectura de controles está separada de la física para que, más adelante,
## [member input_volante] lo mande el Conductor y [member input_pedales] lo mande
## el jugador de los Pedales a través de la red.
##
## Dirección "hacia delante" del coche: eje +Z local (convención de VehicleBody3D).

# ---------------------------------------------------------------------------
# AJUSTES (se pueden cambiar en el Inspector sin tocar el código)
# ---------------------------------------------------------------------------

@export_group("Motor")
## Fuerza que aplica cada rueda con tracción al acelerar.
@export var fuerza_motor: float = 1400.0
## Fuerza del motor al ir en reversa (más débil que hacia delante).
@export var fuerza_reversa: float = 900.0
## Velocidad máxima hacia delante, en km/h.
@export var velocidad_maxima_kmh: float = 90.0
## Velocidad máxima en reversa, en km/h.
@export var velocidad_maxima_reversa_kmh: float = 25.0

@export_group("Frenos")
## Fuerza de frenado cuando el jugador pisa el freno.
@export var fuerza_freno: float = 25.0
## Freno suave que se aplica cuando nadie pisa nada (el coche se va parando solo).
@export var freno_rodando: float = 1.5
## Por debajo de esta velocidad (m/s), pisar el freno pasa a ser marcha atrás.
@export var umbral_reversa: float = 1.0

@export_group("Dirección")
## Ángulo máximo de giro de las ruedas delanteras, en grados.
@export var angulo_giro_max: float = 32.0
## Ángulo de giro que queda a velocidad máxima (menos giro = más estable).
@export var angulo_giro_a_tope: float = 12.0
## Qué tan rápido gira el volante hacia la posición pedida (más alto = más brusco).
@export var velocidad_volante: float = 6.0

@export_group("Estabilidad")
## Si el coche pasa este tiempo (s) volcado, se endereza solo.
@export var tiempo_para_enderezar: float = 2.5
## Si está activado, este coche lee el teclado local.
## En multijugador se desactiva y los valores llegan por red.
@export var controles_locales: bool = true

# ---------------------------------------------------------------------------
# ENTRADAS (lo que en el futuro se sincronizará por red)
# ---------------------------------------------------------------------------

## Volante: -1 = todo a la izquierda, 0 = recto, 1 = todo a la derecha.
## Lo controlará el jugador "Conductor".
var input_volante: float = 0.0
## Pedales: 1 = acelerador a fondo, 0 = nada, -1 = freno/reversa a fondo.
## Lo controlará el jugador "Pedales".
var input_pedales: float = 0.0

# ---------------------------------------------------------------------------
# ESTADO INTERNO
# ---------------------------------------------------------------------------

var _tiempo_volcado: float = 0.0
var _transform_inicial: Transform3D


func _ready() -> void:
	_transform_inicial = global_transform


func _physics_process(delta: float) -> void:
	if controles_locales:
		_leer_controles_locales()

	_aplicar_direccion(delta)
	_aplicar_pedales()
	_revisar_volcadura(delta)


## Lee el teclado y llena las variables de entrada.
## Es la ÚNICA función que toca el Input: para jugar en red basta con
## desactivar [member controles_locales] y escribir input_volante / input_pedales
## desde el código de red.
func _leer_controles_locales() -> void:
	# get_axis devuelve un valor entre -1 y 1 según las teclas pulsadas.
	input_volante = Input.get_axis("volante_izquierda", "volante_derecha")
	input_pedales = Input.get_axis("frenar", "acelerar")

	if Input.is_action_just_pressed("reiniciar_coche"):
		reiniciar()


## Gira las ruedas delanteras suavemente hacia el ángulo pedido.
func _aplicar_direccion(delta: float) -> void:
	# A más velocidad, menos ángulo de giro: así no se vuelca en cada curva.
	var proporcion_velocidad := clampf(absf(obtener_velocidad_frontal()) / _kmh_a_ms(velocidad_maxima_kmh), 0.0, 1.0)
	var angulo_max := lerpf(angulo_giro_max, angulo_giro_a_tope, proporcion_velocidad)

	# En VehicleBody3D, "steering" positivo gira a la IZQUIERDA,
	# por eso se invierte el signo del volante.
	var objetivo := deg_to_rad(-input_volante * angulo_max)
	steering = move_toward(steering, objetivo, velocidad_volante * delta)


## Convierte el valor de los pedales en fuerza de motor o de freno.
func _aplicar_pedales() -> void:
	var velocidad := obtener_velocidad_frontal()

	if input_pedales > 0.0:
		# --- ACELERAR ---
		brake = 0.0
		if velocidad < _kmh_a_ms(velocidad_maxima_kmh):
			engine_force = fuerza_motor * input_pedales
		else:
			engine_force = 0.0

	elif input_pedales < 0.0:
		# --- FRENAR o REVERSA ---
		if velocidad > umbral_reversa:
			# Todavía va hacia delante: frena.
			engine_force = 0.0
			brake = fuerza_freno * -input_pedales
		else:
			# Ya casi está parado (o ya va hacia atrás): marcha atrás.
			brake = 0.0
			if velocidad > -_kmh_a_ms(velocidad_maxima_reversa_kmh):
				engine_force = -fuerza_reversa * -input_pedales
			else:
				engine_force = 0.0

	else:
		# --- SIN PEDALES: se va frenando solo ---
		engine_force = 0.0
		brake = freno_rodando


## Si el coche queda volcado un rato, lo endereza en el mismo sitio.
func _revisar_volcadura(delta: float) -> void:
	# El eje Y local apunta hacia arriba cuando el coche está derecho.
	var volcado := global_transform.basis.y.dot(Vector3.UP) < 0.3
	if volcado and linear_velocity.length() < 2.0:
		_tiempo_volcado += delta
		if _tiempo_volcado >= tiempo_para_enderezar:
			enderezar()
	else:
		_tiempo_volcado = 0.0


## Velocidad hacia delante en m/s (negativa si va en reversa).
func obtener_velocidad_frontal() -> float:
	return linear_velocity.dot(global_transform.basis.z)


## Velocidad actual en km/h (útil para el HUD más adelante).
func obtener_velocidad_kmh() -> float:
	return obtener_velocidad_frontal() * 3.6


## Pone el coche derecho donde está, mirando hacia donde miraba.
func enderezar() -> void:
	var adelante := global_transform.basis.z
	adelante.y = 0.0
	if adelante.length() < 0.1:
		adelante = Vector3.FORWARD
	var nueva_posicion := global_position + Vector3.UP * 1.5
	_teletransportar(Transform3D(Basis.looking_at(-adelante.normalized(), Vector3.UP), nueva_posicion))


## Devuelve el coche al punto de salida.
func reiniciar() -> void:
	_teletransportar(_transform_inicial)


func _teletransportar(nuevo_transform: Transform3D) -> void:
	global_transform = nuevo_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	steering = 0.0
	engine_force = 0.0
	_tiempo_volcado = 0.0


func _kmh_a_ms(kmh: float) -> float:
	return kmh / 3.6

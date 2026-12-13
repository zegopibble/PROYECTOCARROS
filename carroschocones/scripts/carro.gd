extends VehicleBody3D
## Coche principal de "¡Tres Monos al Volante!".
##
## Manejo arcade-mecánico: caja de cambios manual con clutch, motor con RPM
## simuladas, vuelcos posibles y sistema de daño.
##
## ARQUITECTURA MULTIJUGADOR
## Las entradas están separadas por rol. Cada rol solo escribe SUS variables:
##   - Rol 1, El Conductor .......... input_volante
##   - Rol 2, El de los Pedales ..... input_pedales, input_clutch,
##                                    input_subir_marcha, input_bajar_marcha
## La física solo LEE esas variables. Hoy las llena el teclado local
## (_leer_controles_locales); en red se desactiva controles_locales y las
## llena el código de red con lo que manda cada jugador.
##
## Dirección "hacia delante" del coche: eje +Z local (convención de VehicleBody3D).

# ---------------------------------------------------------------------------
# SEÑALES (para el HUD, el sonido y, más adelante, la red)
# ---------------------------------------------------------------------------

signal vida_cambiada(vida_actual: float, vida_maxima: float)
signal destruido
signal marcha_cambiada(marcha: int)
## Se emite cuando un cambio de marcha no entra (motivo = texto para el HUD).
signal cambio_rechazado(motivo: String)
signal reiniciado

# ---------------------------------------------------------------------------
# CONSTANTES
# ---------------------------------------------------------------------------

const MARCHA_REVERSA := -1
const MARCHA_NEUTRAL := 0
const MARCHA_MAXIMA := 5

# ---------------------------------------------------------------------------
# AJUSTES (se cambian en el Inspector sin tocar el código)
# ---------------------------------------------------------------------------

@export_group("Motor")
## Fuerza base del motor por cada rueda con tracción. Cada marcha la multiplica.
@export var fuerza_motor: float = 1300.0
## RPM del motor al ralentí (sin acelerar).
@export var rpm_ralenti: float = 900.0
## RPM máximas: al llegar aquí actúa el corte de inyección (no acelera más).
@export var rpm_maxima: float = 7000.0
## Qué tan rápido se abre/cierra el acelerador (por segundo). Más bajo = más progresivo.
@export var respuesta_acelerador: float = 2.5
## Freno que hace el motor al soltar el acelerador con una marcha metida.
@export var freno_motor: float = 3.0

@export_group("Caja de cambios")
## Velocidad máxima de cada marcha, en km/h. Índice 0 = Reversa, 1..5 = marchas.
@export var velocidades_marcha_kmh: Array[float] = [25.0, 40.0, 70.0, 100.0, 130.0, 155.0]
## Multiplicador de fuerza de cada marcha. Índice 0 = Reversa, 1..5 = marchas.
## Las marchas cortas empujan mucho; las largas corren mucho pero empujan poco.
@export var fuerzas_marcha: Array[float] = [1.6, 1.9, 1.35, 1.0, 0.75, 0.6]
## Cuánto hay que pisar el clutch (0..1) para que entre un cambio.
@export var clutch_minimo_para_cambiar: float = 0.8
## Solo se puede meter reversa por debajo de esta velocidad (km/h).
@export var velocidad_max_para_reversa_kmh: float = 3.0

@export_group("Frenos")
## Fuerza de frenado con el freno a fondo.
@export var fuerza_freno: float = 25.0
## Freno suave que siempre está (rozamiento al rodar).
@export var freno_rodando: float = 1.0

@export_group("Dirección")
## Ángulo máximo de giro de las ruedas delanteras, en grados.
@export var angulo_giro_max: float = 32.0
## Ángulo de giro que queda a alta velocidad.
@export var angulo_giro_a_tope: float = 16.0
## Velocidad (km/h) a la que el giro ya está reducido a angulo_giro_a_tope.
@export var velocidad_giro_reducido_kmh: float = 110.0
## Qué tan rápido gira el volante hacia la posición pedida.
@export var velocidad_volante: float = 6.0

@export_group("Daño")
@export var vida_maxima: float = 100.0
## Cambio brusco de velocidad (m/s en un solo paso de física) a partir del cual
## un golpe hace daño. Frenar o acelerar normal nunca llega a esto.
@export var umbral_impacto: float = 3.0
## Daño por cada m/s de impacto por encima del umbral.
@export var dano_por_impacto: float = 3.0
## Daño por segundo mientras el coche está apoyado sobre el techo.
@export var dano_techo_por_segundo: float = 20.0

@export_group("Red")
## Si está activado, este coche lee el teclado local.
## En multijugador se desactiva y las entradas llegan por red.
@export var controles_locales: bool = true

# ---------------------------------------------------------------------------
# ENTRADAS (lo que se sincronizará por red)
# ---------------------------------------------------------------------------

# --- Rol 1: El Conductor ---
## Volante: -1 = todo a la izquierda, 0 = recto, 1 = todo a la derecha.
var input_volante: float = 0.0

# --- Rol 2: El de los Pedales ---
## Pedales: 1 = acelerador a fondo, 0 = nada, -1 = freno a fondo.
var input_pedales: float = 0.0
## Clutch: 0 = suelto, 1 = pisado a fondo.
var input_clutch: float = 0.0
## Pulsos de cambio: se ponen en true UNA vez y la física los consume.
var input_subir_marcha: bool = false
var input_bajar_marcha: bool = false

# ---------------------------------------------------------------------------
# ESTADO (también lo leerán el HUD y la red)
# ---------------------------------------------------------------------------

## Marcha actual: -1 = R, 0 = N, 1..5.
var marcha: int = MARCHA_NEUTRAL
## RPM simuladas del motor (para el HUD y, más adelante, el sonido).
var rpm_actual: float = 0.0
var vida_actual: float = 0.0
var esta_destruido: bool = false

# ---------------------------------------------------------------------------
# INTERNO
# ---------------------------------------------------------------------------

var _acelerador: float = 0.0  # acelerador suavizado (0..1)
var _velocidad_anterior: Vector3 = Vector3.ZERO
var _transform_inicial: Transform3D
var _material_quemado: StandardMaterial3D
var _transforms_piezas: Dictionary = {}  # pieza -> Transform3D original

# Opcionales: el coche de pruebas los tiene; la camioneta (camioneta.tscn) no.
@onready var _cabina: Node3D = get_node_or_null("Cabina")
@onready var _marca_frente: Node3D = get_node_or_null("MarcaFrente")
@onready var _humo: CPUParticles3D = get_node_or_null("Humo")


func _ready() -> void:
	_transform_inicial = global_transform
	rpm_actual = rpm_ralenti
	vida_actual = vida_maxima

	# Necesario para saber si la carrocería está tocando algo (daño).
	contact_monitor = true
	max_contacts_reported = 8

	# Material oscuro para cuando el coche quede destruido.
	_material_quemado = StandardMaterial3D.new()
	_material_quemado.albedo_color = Color(0.08, 0.07, 0.06)
	_material_quemado.roughness = 1.0

	for pieza in [_cabina, _marca_frente]:
		if pieza:
			_transforms_piezas[pieza] = pieza.transform


func _physics_process(delta: float) -> void:
	if controles_locales:
		_leer_controles_locales()

	if esta_destruido:
		# Destruido: ignora todas las entradas, motor apagado.
		input_subir_marcha = false
		input_bajar_marcha = false
		engine_force = 0.0
		brake = freno_rodando * 3.0
		steering = move_toward(steering, 0.0, delta)
		rpm_actual = move_toward(rpm_actual, 0.0, 4000.0 * delta)
	else:
		_procesar_cambios()
		_aplicar_direccion(delta)
		_aplicar_motor_y_frenos(delta)

	_revisar_dano(delta)


# ---------------------------------------------------------------------------
# CONTROLES
# ---------------------------------------------------------------------------

## Lee el teclado y llena las variables de entrada.
## Es la ÚNICA función que toca el Input.
func _leer_controles_locales() -> void:
	# Rol 1: El Conductor
	input_volante = Input.get_axis("volante_izquierda", "volante_derecha")

	# Rol 2: El de los Pedales
	input_pedales = Input.get_axis("frenar", "acelerar")
	input_clutch = Input.get_action_strength("clutch")
	if Input.is_action_just_pressed("subir_marcha"):
		input_subir_marcha = true
	if Input.is_action_just_pressed("bajar_marcha"):
		input_bajar_marcha = true

	# Tecla de pruebas (no pertenece a ningún rol).
	if Input.is_action_just_pressed("reiniciar_coche"):
		reiniciar()


# ---------------------------------------------------------------------------
# CAJA DE CAMBIOS
# ---------------------------------------------------------------------------

func _procesar_cambios() -> void:
	if input_subir_marcha:
		_intentar_cambio(marcha + 1)
	if input_bajar_marcha:
		_intentar_cambio(marcha - 1)
	# Los pulsos se consumen siempre, entren o no.
	input_subir_marcha = false
	input_bajar_marcha = false


func _intentar_cambio(nueva_marcha: int) -> void:
	nueva_marcha = clampi(nueva_marcha, MARCHA_REVERSA, MARCHA_MAXIMA)
	if nueva_marcha == marcha:
		return

	if input_clutch < clutch_minimo_para_cambiar:
		cambio_rechazado.emit("¡Pisa el clutch para cambiar!")
		return

	if nueva_marcha == MARCHA_REVERSA and obtener_velocidad_frontal() * 3.6 > velocidad_max_para_reversa_kmh:
		cambio_rechazado.emit("¡CRRRK! Detén el coche para meter reversa")
		return

	marcha = nueva_marcha
	marcha_cambiada.emit(marcha)


## Texto de la marcha para el HUD: "R", "N" o "1".."5".
func obtener_nombre_marcha() -> String:
	if marcha == MARCHA_REVERSA:
		return "R"
	if marcha == MARCHA_NEUTRAL:
		return "N"
	return str(marcha)


# ---------------------------------------------------------------------------
# MOTOR, FRENOS Y DIRECCIÓN
# ---------------------------------------------------------------------------

## Gira las ruedas delanteras suavemente hacia el ángulo pedido.
func _aplicar_direccion(delta: float) -> void:
	var proporcion := clampf(absf(obtener_velocidad_kmh()) / velocidad_giro_reducido_kmh, 0.0, 1.0)
	var angulo_max := lerpf(angulo_giro_max, angulo_giro_a_tope, proporcion)
	# En VehicleBody3D, "steering" positivo gira a la IZQUIERDA.
	var objetivo := deg_to_rad(-input_volante * angulo_max)
	steering = move_toward(steering, objetivo, velocidad_volante * delta)


func _aplicar_motor_y_frenos(delta: float) -> void:
	var pedal_acelerador := maxf(input_pedales, 0.0)
	var pedal_freno := maxf(-input_pedales, 0.0)

	# El acelerador se abre poco a poco: la potencia llega progresiva.
	_acelerador = move_toward(_acelerador, pedal_acelerador, respuesta_acelerador * delta)

	# Cuánto está conectado el motor a las ruedas (0 = clutch a fondo o neutral).
	var conexion := 1.0 - clampf(input_clutch, 0.0, 1.0)
	if marcha == MARCHA_NEUTRAL:
		conexion = 0.0

	var fuerza := 0.0
	var freno_total := freno_rodando + fuerza_freno * pedal_freno
	var rpm_objetivo := rpm_ralenti + _acelerador * (rpm_maxima - rpm_ralenti)  # motor en vacío

	if marcha != MARCHA_NEUTRAL:
		var indice := _indice_marcha()
		var velocidad_max_marcha := velocidades_marcha_kmh[indice] / 3.6
		# Proporción de RPM según la velocidad de las ruedas en esta marcha
		# (0 = parado, 1 = tope de la marcha, >1 = pasado de vueltas).
		var proporcion_rpm := absf(obtener_velocidad_frontal()) / velocidad_max_marcha

		if conexion > 0.5:
			# Con el clutch soltado, las RPM las marcan las ruedas.
			rpm_objetivo = maxf(rpm_ralenti, proporcion_rpm * rpm_maxima)

		if proporcion_rpm < 1.0:
			fuerza = fuerza_motor * fuerzas_marcha[indice] * _curva_de_par(proporcion_rpm) * _acelerador * conexion
		else:
			# Pasado de vueltas (por ejemplo, bajar a 1ª yendo rápido): el motor frena.
			freno_total += freno_motor * (proporcion_rpm - 1.0) * 10.0 * conexion

		# Freno motor al soltar el acelerador (más fuerte en marchas cortas).
		freno_total += freno_motor * fuerzas_marcha[indice] * (1.0 - _acelerador) * conexion

		if marcha == MARCHA_REVERSA:
			fuerza = -fuerza

	engine_force = fuerza
	brake = freno_total
	rpm_actual = lerpf(rpm_actual, rpm_objetivo, 1.0 - exp(-8.0 * delta))


## Curva de par simplificada del motor según la proporción de RPM (0..1).
## Empuja poco a bajas vueltas, mucho a medias y se cae cerca del corte.
func _curva_de_par(proporcion_rpm: float) -> float:
	if proporcion_rpm < 0.85:
		return 0.3 + 0.7 * smoothstep(0.0, 0.6, proporcion_rpm)
	return lerpf(1.0, 0.0, (proporcion_rpm - 0.85) / 0.15)


func _indice_marcha() -> int:
	# Reversa usa el índice 0 de las tablas; las marchas 1..5 usan su número.
	return 0 if marcha == MARCHA_REVERSA else marcha


# ---------------------------------------------------------------------------
# DAÑO Y DESTRUCCIÓN
# ---------------------------------------------------------------------------

func _revisar_dano(delta: float) -> void:
	var tocando_algo := get_contact_count() > 0

	# 1) Golpes: un cambio de velocidad muy brusco mientras la carrocería toca algo.
	var cambio_velocidad := (linear_velocity - _velocidad_anterior).length()
	if tocando_algo and cambio_velocidad > umbral_impacto:
		recibir_dano((cambio_velocidad - umbral_impacto) * dano_por_impacto)
	_velocidad_anterior = linear_velocity

	# 2) Volcado sobre el techo: daño continuo.
	var boca_abajo := global_transform.basis.y.dot(Vector3.UP) < -0.5
	if boca_abajo and tocando_algo:
		recibir_dano(dano_techo_por_segundo * delta)


func recibir_dano(cantidad: float) -> void:
	if esta_destruido or cantidad <= 0.0:
		return
	vida_actual = maxf(vida_actual - cantidad, 0.0)
	vida_cambiada.emit(vida_actual, vida_maxima)
	if vida_actual <= 0.0:
		_destruir()


func _destruir() -> void:
	esta_destruido = true
	marcha = MARCHA_NEUTRAL
	engine_force = 0.0

	# Cambio visual: todo se oscurece y las piezas se desprenden un poco.
	for malla in _obtener_mallas():
		malla.material_override = _material_quemado
	if _cabina:
		_cabina.transform = _transforms_piezas[_cabina] \
			* Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(18)).rotated(Vector3.RIGHT, deg_to_rad(-10)), Vector3(0.15, -0.12, 0))
	if _marca_frente:
		_marca_frente.transform = _transforms_piezas[_marca_frente] \
			* Transform3D(Basis(Vector3.RIGHT, deg_to_rad(70)), Vector3(0, -0.35, 0.1))
	if _humo:
		_humo.emitting = true

	destruido.emit()


func _restaurar_aspecto() -> void:
	for malla in _obtener_mallas():
		malla.material_override = null
	for pieza in _transforms_piezas:
		pieza.transform = _transforms_piezas[pieza]
	if _humo:
		_humo.emitting = false


func _obtener_mallas() -> Array[MeshInstance3D]:
	var mallas: Array[MeshInstance3D] = []
	for nodo in find_children("*", "MeshInstance3D", true, false):
		mallas.append(nodo)
	return mallas


# ---------------------------------------------------------------------------
# UTILIDADES
# ---------------------------------------------------------------------------

## Velocidad hacia delante en m/s (negativa si va hacia atrás).
func obtener_velocidad_frontal() -> float:
	return linear_velocity.dot(global_transform.basis.z)


## Velocidad actual en km/h.
func obtener_velocidad_kmh() -> float:
	return obtener_velocidad_frontal() * 3.6


## Devuelve el coche al punto de salida, reparado y en neutral.
func reiniciar() -> void:
	global_transform = _transform_inicial
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	# Con Jolt, cambiar global_transform no siempre teletransporta el cuerpo:
	# se le dice directo al servidor de física.
	var rid := get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, _transform_inicial)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	_velocidad_anterior = Vector3.ZERO
	steering = 0.0
	engine_force = 0.0
	_acelerador = 0.0
	marcha = MARCHA_NEUTRAL
	rpm_actual = rpm_ralenti
	vida_actual = vida_maxima
	esta_destruido = false
	_restaurar_aspecto()
	vida_cambiada.emit(vida_actual, vida_maxima)
	marcha_cambiada.emit(marcha)
	reiniciado.emit()

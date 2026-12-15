extends VehicleBody3D
## Coche principal de "¡Tres Monos al Volante!".
##
## Manejo arcade sencillo (diseño original): solo dos pedales.
##   W = acelerar.  S = frenar y, ya detenido, reversa.
## Sin clutch ni cambios. Motor con RPM simuladas (HUD/sonido), vuelcos y daño.
##
## ARQUITECTURA MULTIJUGADOR
## Las entradas están separadas por rol. Cada rol solo escribe SUS variables:
##   - Rol 1, El Conductor .......... input_volante
##   - Rol 2, El de los Pedales ..... input_pedales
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
## Se emite cuando el coche pasa de avanzar (1) a reversa (-1) o a detenido (0).
signal marcha_cambiada(marcha: int)
## Aviso corto para el HUD (se conserva por compatibilidad).
@warning_ignore("unused_signal")
signal cambio_rechazado(motivo: String)
signal reiniciado

# ---------------------------------------------------------------------------
# CONSTANTES
# ---------------------------------------------------------------------------

const MARCHA_REVERSA := -1
const MARCHA_NEUTRAL := 0
const MARCHA_ADELANTE := 1

# ---------------------------------------------------------------------------
# AJUSTES (se cambian en el Inspector sin tocar el código)
# ---------------------------------------------------------------------------

@export_group("Motor")
## Fuerza base del motor por cada rueda con tracción.
@export var fuerza_motor: float = 1300.0
## RPM del motor al ralentí (sin acelerar).
@export var rpm_ralenti: float = 900.0
## RPM máximas: al llegar aquí actúa el corte de inyección (no acelera más).
@export var rpm_maxima: float = 7000.0
## Qué tan rápido se abre/cierra el acelerador (por segundo). Más bajo = más progresivo.
@export var respuesta_acelerador: float = 2.5
## Freno que hace el motor al soltar el acelerador.
@export var freno_motor: float = 3.0

@export_group("Velocidad")
## Velocidad máxima hacia adelante, en km/h.
@export var velocidad_max_kmh: float = 100.0
## Velocidad máxima en reversa, en km/h.
@export var velocidad_reversa_kmh: float = 22.0
## Multiplicador de empuje (adelante). La reversa usa multiplicador_reversa.
@export var multiplicador_fuerza: float = 1.45
@export var multiplicador_reversa: float = 1.2
## Por debajo de esta velocidad (km/h), mantener S ya no frena: echa reversa.
@export var velocidad_para_reversa_kmh: float = 3.0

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
## Pedales: 1 = acelerador a fondo, 0 = nada, -1 = freno a fondo (o reversa ya detenido).
var input_pedales: float = 0.0

# ---------------------------------------------------------------------------
# ESTADO (también lo leerán el HUD y la red)
# ---------------------------------------------------------------------------

## Sentido actual: -1 = reversa, 0 = detenido/neutral, 1 = adelante. Lo decide la física.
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
		engine_force = 0.0
		brake = freno_rodando * 3.0
		steering = move_toward(steering, 0.0, delta)
		rpm_actual = move_toward(rpm_actual, 0.0, 4000.0 * delta)
	else:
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

	# Tecla de pruebas (no pertenece a ningún rol).
	if Input.is_action_just_pressed("reiniciar_coche"):
		reiniciar()


## Texto del sentido para el HUD: "R", "N" o "D".
func obtener_nombre_marcha() -> String:
	if marcha == MARCHA_REVERSA:
		return "R"
	if marcha == MARCHA_NEUTRAL:
		return "N"
	return "D"


func _poner_marcha(m: int) -> void:
	if m != marcha:
		marcha = m
		marcha_cambiada.emit(marcha)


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
	var v_kmh := obtener_velocidad_kmh()   # + adelante, - atrás

	# Qué pide el pie: empujar hacia adelante, hacia atrás, o frenar.
	var empuje := 0.0   # 1 = adelante, -1 = atrás
	var freno_total := freno_rodando
	if pedal_acelerador > 0.0:
		if v_kmh < -velocidad_para_reversa_kmh:
			freno_total += fuerza_freno * pedal_acelerador   # iba de reversa: primero frena
		else:
			empuje = pedal_acelerador
	elif pedal_freno > 0.0:
		if v_kmh > velocidad_para_reversa_kmh:
			freno_total += fuerza_freno * pedal_freno         # frena
		else:
			empuje = -pedal_freno                             # detenido: reversa
	else:
		freno_total += freno_motor * 0.5

	if empuje > 0.0:
		_poner_marcha(MARCHA_ADELANTE)
	elif empuje < 0.0:
		_poner_marcha(MARCHA_REVERSA)
	elif absf(v_kmh) < 1.0:
		_poner_marcha(MARCHA_NEUTRAL)

	# El acelerador se abre poco a poco: la potencia llega progresiva.
	_acelerador = move_toward(_acelerador, absf(empuje), respuesta_acelerador * delta)

	var fuerza := 0.0
	var tope := velocidad_max_kmh if marcha != MARCHA_REVERSA else velocidad_reversa_kmh
	var proporcion := clampf(absf(v_kmh) / tope, 0.0, 1.2)
	if marcha == MARCHA_ADELANTE:
		fuerza = fuerza_motor * multiplicador_fuerza * _curva_de_par(proporcion) * _acelerador
	elif marcha == MARCHA_REVERSA:
		fuerza = -fuerza_motor * multiplicador_reversa * _curva_de_par(proporcion) * _acelerador

	engine_force = fuerza
	brake = freno_total
	var rpm_objetivo := rpm_ralenti + clampf(maxf(proporcion, _acelerador * 0.35), 0.0, 1.0) * (rpm_maxima - rpm_ralenti)
	rpm_actual = lerpf(rpm_actual, rpm_objetivo, 1.0 - exp(-8.0 * delta))


## Empuje según la proporción de velocidad (0..1 del tope): arranca con ganas,
## se mantiene y se cae cerca del tope para no pasarse.
func _curva_de_par(proporcion: float) -> float:
	if proporcion < 0.8:
		return 0.8 + 0.2 * smoothstep(0.0, 0.3, proporcion)
	return clampf(lerpf(1.0, 0.0, (proporcion - 0.8) / 0.2), 0.0, 1.0)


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

extends CanvasLayer
## HUD temporal para probar el coche: velocidad, marcha, RPM, clutch y vida.
## No es el HUD final del juego (cada rol tendrá su propia pantalla).

## El coche que se muestra. Se asigna en el Inspector.
@export var carro: VehicleBody3D

@onready var _velocidad: Label = %Velocidad
@onready var _marcha: Label = %Marcha
@onready var _rpm: ProgressBar = %BarraRPM
@onready var _rpm_texto: Label = %RPM
@onready var _clutch: Label = %Clutch
@onready var _vida_texto: Label = %VidaTexto
@onready var _vida: ProgressBar = %BarraVida
@onready var _aviso_cambio: Label = %AvisoCambio
@onready var _aviso_destruido: Label = %AvisoDestruido

var _tiempo_aviso: float = 0.0


func _ready() -> void:
	_aviso_cambio.visible = false
	_aviso_destruido.visible = false
	if carro:
		carro.cambio_rechazado.connect(_on_cambio_rechazado)
		carro.destruido.connect(func(): _aviso_destruido.visible = true)
		carro.reiniciado.connect(func(): _aviso_destruido.visible = false)


func _process(delta: float) -> void:
	if not carro:
		return

	_velocidad.text = "%d km/h" % roundi(absf(carro.obtener_velocidad_kmh()))
	_marcha.text = "Marcha: %s" % carro.obtener_nombre_marcha()

	_rpm.max_value = carro.rpm_maxima
	_rpm.value = carro.rpm_actual
	_rpm_texto.text = "RPM: %d" % roundi(carro.rpm_actual)
	# La barra de RPM se pone roja cerca del corte.
	_rpm.modulate = Color(1, 0.3, 0.3) if carro.rpm_actual > carro.rpm_maxima * 0.85 else Color.WHITE

	var pisado: bool = carro.input_clutch >= carro.clutch_minimo_para_cambiar
	_clutch.text = "Clutch: PISADO" if pisado else "Clutch: suelto"
	_clutch.modulate = Color(0.4, 1, 0.4) if pisado else Color(1, 1, 1, 0.6)

	_vida.max_value = carro.vida_maxima
	_vida.value = carro.vida_actual
	_vida_texto.text = "Vida: %d / %d" % [ceili(carro.vida_actual), roundi(carro.vida_maxima)]
	var proporcion_vida: float = carro.vida_actual / carro.vida_maxima
	_vida.modulate = Color(0.4, 1, 0.4).lerp(Color(1, 0.25, 0.2), 1.0 - proporcion_vida)

	if _tiempo_aviso > 0.0:
		_tiempo_aviso -= delta
		_aviso_cambio.visible = _tiempo_aviso > 0.0


func _on_cambio_rechazado(motivo: String) -> void:
	_aviso_cambio.text = motivo
	_aviso_cambio.visible = true
	_tiempo_aviso = 1.5

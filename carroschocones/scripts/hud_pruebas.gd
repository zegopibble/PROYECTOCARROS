extends CanvasLayer
## HUD temporal para probar el coche: velocidad, sentido (adelante / reversa), vida,
## aviso de la señal del navegante y la ayuda de controles (Tab la oculta / muestra).
## No es el HUD final del juego (cada rol tendrá su propia pantalla).

## El coche que se muestra. Se asigna en el Inspector.
@export var carro: VehicleBody3D
## La ayuda de controles empieza visible.
@export var ayuda_visible := true

@onready var _velocidad: Label = %Velocidad
@onready var _marcha: Label = %Marcha
@onready var _rpm: ProgressBar = %BarraRPM
@onready var _vida_texto: Label = %VidaTexto
@onready var _vida: ProgressBar = %BarraVida
@onready var _aviso_cambio: Label = %AvisoCambio
@onready var _aviso_senal: Label = %AvisoSenal
@onready var _aviso_destruido: Label = %AvisoDestruido
@onready var _ayuda: Control = %Ayuda
@onready var _pista_ayuda: Label = %PistaAyuda

var _tiempo_aviso: float = 0.0
const SENTIDO := {-1: "Reversa", 0: "Detenido", 1: "Adelante"}


func _ready() -> void:
	_aviso_cambio.visible = false
	_aviso_senal.visible = false
	_aviso_destruido.visible = false
	_poner_ayuda(ayuda_visible)
	if carro:
		carro.cambio_rechazado.connect(_on_cambio_rechazado)
		carro.destruido.connect(func(): _aviso_destruido.visible = true)
		carro.reiniciado.connect(func(): _aviso_destruido.visible = false)
		var danos := carro.get_node_or_null("DanosCamioneta")
		if danos and danos.has_signal("senal_cambiada"):
			danos.senal_cambiada.connect(func(alzada: bool): _aviso_senal.visible = alzada)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		_poner_ayuda(not _ayuda.visible)
		get_viewport().set_input_as_handled()


func _poner_ayuda(si: bool) -> void:
	_ayuda.visible = si
	_pista_ayuda.visible = not si


func _process(delta: float) -> void:
	if not carro:
		return

	_velocidad.text = "%d km/h" % roundi(absf(carro.obtener_velocidad_kmh()))
	_marcha.text = SENTIDO.get(carro.marcha, "")
	_marcha.modulate = Color(1, 0.75, 0.3) if carro.marcha == -1 else Color.WHITE

	_rpm.max_value = carro.rpm_maxima
	_rpm.value = carro.rpm_actual
	# La barra del motor se pone roja cerca del tope.
	_rpm.modulate = Color(1, 0.3, 0.3) if carro.rpm_actual > carro.rpm_maxima * 0.85 else Color.WHITE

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

extends Camera3D
## Cámara que sigue al coche desde atrás con un poco de retraso suave.
##
## Es hija del coche en la escena, pero usa "top_level" para moverse por su
## cuenta: así no tiembla con cada bache ni gira de golpe con el coche.

## Distancia detrás del coche, en metros.
@export var distancia: float = 7.0
## Altura sobre el coche, en metros.
@export var altura: float = 3.0
## Qué tan rápido alcanza su posición (más alto = más pegada al coche).
@export var suavizado: float = 5.0
## Altura del punto al que mira (un poco por encima del coche).
@export var altura_mirada: float = 1.0

@onready var _objetivo: Node3D = get_parent()


func _ready() -> void:
	top_level = true
	global_position = _posicion_deseada()
	look_at(_punto_mirada(), Vector3.UP)


func _physics_process(delta: float) -> void:
	var t := 1.0 - exp(-suavizado * delta)
	global_position = global_position.lerp(_posicion_deseada(), t)
	look_at(_punto_mirada(), Vector3.UP)


func _posicion_deseada() -> Vector3:
	# Detrás del coche = en su eje -Z (el coche mira hacia +Z).
	var atras := -_objetivo.global_transform.basis.z
	atras.y = 0.0
	if atras.length() < 0.1:
		atras = Vector3.BACK
	return _objetivo.global_position + atras.normalized() * distancia + Vector3.UP * altura


func _punto_mirada() -> Vector3:
	return _objetivo.global_position + Vector3.UP * altura_mirada

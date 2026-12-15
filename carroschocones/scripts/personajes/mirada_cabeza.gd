extends SkeletonModifier3D
## Gira la cabeza (hueso Craneo) hacia donde mira el jugador, para que los demás vean a dónde voltea.
## Lo agrega character_skin_controller.gd; se usa con personaje.set_mirada(yaw, pitch).

## Giro máximo de la cabeza (grados). La cámara puede girar más; la cabeza llega hasta aquí.
@export var giro_max := 75.0
@export var inclinacion_max := 40.0
## Qué tan rápido sigue la cabeza a la mirada.
@export var suavidad := 18.0

var yaw := 0.0     # radianes, + = hacia la izquierda del personaje
var pitch := 0.0   # radianes, + = hacia arriba
var _yaw_s := 0.0
var _pitch_s := 0.0
var _craneo := -1


func _ready() -> void:
	var sk := get_skeleton()
	if sk:
		_craneo = sk.find_bone("Craneo")


func _process_modification_with_delta(delta: float) -> void:
	if _craneo < 0:
		return
	var t := 1.0 - exp(-suavidad * delta)
	_yaw_s = lerpf(_yaw_s, clampf(yaw, -deg_to_rad(giro_max), deg_to_rad(giro_max)), t)
	_pitch_s = lerpf(_pitch_s, clampf(pitch, -deg_to_rad(inclinacion_max), deg_to_rad(inclinacion_max)), t)
	if absf(_yaw_s) < 0.0001 and absf(_pitch_s) < 0.0001:
		return
	var sk := get_skeleton()
	var g := sk.get_bone_global_pose(_craneo)
	# el personaje mira a +Z: girar sobre Y hacia +X es voltear a su izquierda; mirar arriba es -X
	g.basis = Basis(Vector3.UP, _yaw_s) * Basis(Vector3.RIGHT, -_pitch_s) * g.basis
	sk.set_bone_global_pose(_craneo, g)

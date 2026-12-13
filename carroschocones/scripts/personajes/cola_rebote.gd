class_name ColaRebote
extends SkeletonModifier3D
## Rebote de la cola (Cola_1 + Cola_2) después de las animaciones.
## - "lado" acomoda la cola en el asiento: +1 hacia la izquierda del personaje,
##   -1 hacia la derecha, 0 atrás (levantada para no atravesar el respaldo).
## - un resorte la hace rebotar con las aceleraciones del personaje (frenazos, choques).

@export var hueso_base := "Cola_1"
@export var hueso_punta := "Cola_2"
@export_range(-1.0, 1.0) var lado := 0.0
## Ángulo (grados) que gira la cola hacia el lado.
@export var giro_lado := 95.0
## Cuánto se levanta la cola cuando va atrás (lado = 0).
@export var elevacion_atras := 55.0
@export var rigidez := 55.0
@export var amortiguacion := 6.0
## Sensibilidad a la aceleración del personaje.
@export var fuerza := 0.035
@export var meneo := 6.0

var _ang := Vector2.ZERO
var _vel := Vector2.ZERO
var _pos_prev := Vector3.ZERO
var _vel_prev := Vector3.ZERO
var _t := 0.0
var _primero := true


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or delta <= 0.0:
		return
	var i1 := sk.find_bone(hueso_base)
	var i2 := sk.find_bone(hueso_punta)
	if i1 < 0 or i2 < 0:
		return
	_t += delta

	# aceleración del personaje en su propio espacio
	var pos := sk.global_position
	if _primero:
		_pos_prev = pos
		_primero = false
	var vel := (pos - _pos_prev) / delta
	var acc := (vel - _vel_prev) / delta
	_pos_prev = pos
	_vel_prev = vel
	var a := sk.global_basis.inverse() * acc
	var objetivo := Vector2(clampf(-a.x * fuerza, -1.0, 1.0), clampf(a.z * fuerza, -1.0, 1.0))
	var empuje := (objetivo - _ang) * rigidez - _vel * amortiguacion
	_vel += empuje * delta
	_ang += _vel * delta
	_ang = _ang.clamp(Vector2(-1.2, -1.2), Vector2(1.2, 1.2))

	var meneo_rad := deg_to_rad(meneo) * sin(_t * 2.2)
	var giro := deg_to_rad(-giro_lado * lado) + _ang.x + meneo_rad
	var alza := deg_to_rad(elevacion_atras * (1.0 - absf(lado))) + _ang.y

	# Cola_1: girar alrededor del "arriba" del esqueleto y levantar alrededor de su derecha
	var padre := sk.get_bone_parent(i1)
	var base_padre: Basis = sk.get_bone_global_pose(padre).basis if padre >= 0 else Basis()
	var arriba := (base_padre.inverse() * Vector3.UP).normalized()
	var derecha := (base_padre.inverse() * Vector3.RIGHT).normalized()
	var rest1 := sk.get_bone_rest(i1).basis.get_rotation_quaternion()
	var q1 := Quaternion(arriba, giro) * Quaternion(derecha, -alza) * rest1
	sk.set_bone_pose_rotation(i1, q1)

	# Cola_2 (el hueso del rebote): se dobla más con el resorte
	var base_1 := sk.get_bone_global_rest(i1).basis
	var arriba2 := (base_1.inverse() * Vector3.UP).normalized()
	var derecha2 := (base_1.inverse() * Vector3.RIGHT).normalized()
	var rest2 := sk.get_bone_rest(i2).basis.get_rotation_quaternion()
	var q2 := Quaternion(arriba2, _ang.x * 1.6 + meneo_rad * 1.5) * Quaternion(derecha2, -_ang.y * 1.6) * rest2
	sk.set_bone_pose_rotation(i2, q2)

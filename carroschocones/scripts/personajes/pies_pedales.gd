extends SkeletonModifier3D
## Pone las botitas flotantes del personaje de pedales sobre los pedales y las sigue cuando se
## pisan. Bota izquierda -> freno, bota derecha -> acelerador.
## Va como hijo del Skeleton3D; lo agrega tripulacion.gd.

@export var pedal_izquierdo: Node3D   # freno
@export var pedal_derecho: Node3D     # acelerador
## Qué tan abajo del borde superior del pedal se apoya la bota (m).
@export var bajar_apoyo := 0.05
## Separación de la bota respecto a la cara del pedal, hacia el personaje (m).
@export var separacion := 0.045

var _huesos := {}    # "L"/"R" -> índice del hueso del pie
var _apoyo := {}     # "L"/"R" -> Vector3 punto de apoyo en coordenadas locales del pedal
var _listo := false


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for lado in ["L", "R"]:
		var i := sk.find_bone("Pie_" + lado)
		if i < 0:
			push_warning("PiesPedales: falta el hueso Pie_" + lado)
			return
		_huesos[lado] = i
	_apoyo["L"] = _punto_apoyo(pedal_izquierdo)
	_apoyo["R"] = _punto_apoyo(pedal_derecho)
	_listo = pedal_izquierdo != null and pedal_derecho != null


## Centro de la parte de arriba del pedal (donde va la suela), en coordenadas del pedal.
func _punto_apoyo(pedal: Node3D) -> Vector3:
	if pedal == null:
		return Vector3.ZERO
	var caja := AABB()
	var primero := true
	var mallas: Array = pedal.find_children("*", "MeshInstance3D", true, false)
	if pedal is MeshInstance3D:
		mallas.append(pedal)
	for m in mallas:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var c: AABB = pedal.global_transform.affine_inverse() * mi.global_transform * mi.mesh.get_aabb()
		caja = c if primero else caja.merge(c)
		primero = false
	if primero:
		return Vector3.ZERO
	return Vector3(caja.get_center().x, caja.end.y - bajar_apoyo, caja.get_center().z)


func _process_modification_with_delta(_delta: float) -> void:
	if not _listo:
		return
	var sk := get_skeleton()
	var a_esqueleto := sk.global_transform.affine_inverse()
	var hacia_personaje := -sk.global_basis.z.normalized()   # el personaje mira a +Z: atrás = -Z
	for lado in _huesos:
		var pedal: Node3D = pedal_izquierdo if lado == "L" else pedal_derecho
		if not is_instance_valid(pedal):
			continue
		var apoyo: Vector3 = _apoyo[lado]
		var punto: Vector3 = pedal.global_transform * apoyo + hacia_personaje * separacion
		var i: int = _huesos[lado]
		# la punta de la bota (adelante, +Z) sube por el pedal
		var rest_g: Basis = sk.global_basis * sk.get_bone_global_rest(i).basis
		var adelante := sk.global_basis.z.normalized()
		var arriba_pedal := pedal.global_basis.y.normalized()
		var inclinar := Basis(Quaternion(adelante, (adelante * 0.6 + arriba_pedal * 0.4).normalized()))
		sk.set_bone_global_pose(i, a_esqueleto * Transform3D(inclinar * rest_g, punto))

extends SkeletonModifier3D
## Pone los pies del personaje de pedales sobre los pedales (IK de dos huesos por pierna) y los
## sigue cuando se pisan. Pie izquierdo -> freno, pie derecho -> acelerador.
## Va como hijo del Skeleton3D; lo agrega tripulacion.gd.

@export var pedal_izquierdo: Node3D   # freno
@export var pedal_derecho: Node3D     # acelerador
## Qué tan abajo del borde superior del pedal se apoya el pie (m).
@export var bajar_apoyo := 0.05
## Hacia dónde se doblan las rodillas (coordenadas del personaje: arriba y un poco afuera).
@export var rodilla_hacia := Vector3(0.25, 1.0, 0.2)

var _huesos := {}    # "L"/"R" -> [muslo, pantorrilla, pie]
var _apoyo := {}     # "L"/"R" -> Vector3 punto de apoyo en coordenadas locales del pedal
var _listo := false
var depuracion := {}   # último objetivo y alcance por pierna (para pruebas)


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for lado in ["L", "R"]:
		var ids := [sk.find_bone("Pierna_Sup_" + lado), sk.find_bone("Pierna_Inf_" + lado), sk.find_bone("Pie_" + lado)]
		if -1 in ids:
			push_warning("PiesPedales: faltan huesos de la pierna " + lado)
			return
		_huesos[lado] = ids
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
	for lado in _huesos:
		var pedal: Node3D = pedal_izquierdo if lado == "L" else pedal_derecho
		if not is_instance_valid(pedal):
			continue
		var apoyo: Vector3 = _apoyo[lado]
		var objetivo: Vector3 = a_esqueleto * (pedal.global_transform * apoyo)
		var s := 1.0 if lado == "L" else -1.0
		var polo := Vector3(rodilla_hacia.x * s, rodilla_hacia.y, rodilla_hacia.z).normalized()
		var arriba_pedal := (a_esqueleto.basis * pedal.global_basis.y).normalized()
		_resolver_pierna(sk, _huesos[lado], objetivo, polo, arriba_pedal)


func _resolver_pierna(sk: Skeleton3D, ids: Array, objetivo: Vector3, polo: Vector3, arriba_pedal: Vector3) -> void:
	var g1 := sk.get_bone_global_pose(ids[0])
	var g2 := sk.get_bone_global_pose(ids[1])
	var g3 := sk.get_bone_global_pose(ids[2])
	var a := g1.origin
	var b := g2.origin
	var c := g3.origin
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var hacia := objetivo - a
	var d := clampf(hacia.length(), 0.01, (l1 + l2) * 0.999)
	depuracion[ids[0]] = "cadera %s objetivo %s distancia %.3f pierna %.3f" % [a.snapped(Vector3.ONE * 0.01), objetivo.snapped(Vector3.ONE * 0.01), hacia.length(), l1 + l2]
	var dir := hacia.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var pol := polo - dir * polo.dot(dir)
	if pol.length() < 0.001:
		pol = Vector3.UP - dir * Vector3.UP.dot(dir)
	pol = pol.normalized()
	var rodilla := a + dir * (cos_a * l1) + pol * (sqrt(1.0 - cos_a * cos_a) * l1)
	g1.basis = Basis(Quaternion((b - a).normalized(), (rodilla - a).normalized())) * g1.basis
	sk.set_bone_global_pose(ids[0], g1)
	g2 = sk.get_bone_global_pose(ids[1])
	var b2 := g2.origin
	var c2 := sk.get_bone_global_pose(ids[2]).origin
	g2.basis = Basis(Quaternion((c2 - b2).normalized(), (a + dir * d - b2).normalized())) * g2.basis
	sk.set_bone_global_pose(ids[1], g2)
	# pie: la planta sobre el pedal (el eje del hueso del pie apunta hacia arriba del pedal)
	g3 = sk.get_bone_global_pose(ids[2])
	var eje_pie := g3.basis.y.normalized()
	g3.basis = Basis(Quaternion(eje_pie, arriba_pedal)) * g3.basis
	sk.set_bone_global_pose(ids[2], g3)

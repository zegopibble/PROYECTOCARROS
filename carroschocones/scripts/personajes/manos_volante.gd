class_name ManosVolante
extends SkeletonModifier3D
## Mantiene las manos del conductor agarradas al aro del volante mientras gira (IK de dos huesos
## por brazo). Va como hijo del Skeleton3D del personaje; lo agrega tripulacion.gd.
##
## Los agarres se calculan en el plano del volante: mano izquierda a las 9 y derecha a las 3
## (vistas desde el conductor) y giran con el volante hasta un límite, para que los brazos
## no se crucen de más.

## Nodo del volante de la camioneta (gira sobre su eje Y local).
@export var volante: Node3D
## Camioneta (con input_volante) y su DanosCamioneta (con giro_visual_volante): de ahí sale el giro
## exacto del volante, aunque dé más de media vuelta. Si faltan, se mide del nodo del volante.
@export var camioneta: Node
@export var danos: Node
## Radio del aro donde se agarran las manos (m). 0 = se calcula de la malla.
@export var radio := 0.0
## Giro máximo que siguen las manos (grados); más allá el volante resbala bajo las manos.
@export var giro_max_manos := 120.0
## Separación de la muñeca respecto al aro, hacia el hombro (m).
@export var distancia_muneca := 0.075
## Hacia dónde se doblan los codos (en coordenadas del personaje: afuera y abajo).
@export var codo_hacia := Vector3(1.0, -0.6, 0.0)

var _huesos := {}            # "L"/"R" -> [sup, inf, mano, dedos]
var _base_volante: Basis     # orientación del volante sin girar (relativa a su padre)
var _listo := false


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for lado in ["L", "R"]:
		var ids := [sk.find_bone("Brazo_Sup_" + lado), sk.find_bone("Brazo_Inf_" + lado), sk.find_bone("Mano_" + lado),
			sk.find_bone("Dedos_" + lado)]
		if -1 in ids:
			push_warning("ManosVolante: faltan huesos del brazo " + lado)
			return
		_huesos[lado] = ids
	if volante:
		_base_volante = volante.transform.basis
		if radio <= 0.0:
			radio = _radio_de_malla()
	_listo = true


func _radio_de_malla() -> float:
	var r := 0.0
	for mi in volante.find_children("*", "MeshInstance3D", true, false) + ([volante] if volante is MeshInstance3D else []):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var caja: AABB = volante.global_transform.affine_inverse() * m.global_transform * m.mesh.get_aabb()
		r = maxf(r, maxf(caja.size.x, caja.size.z) * 0.5)
	return r * 0.9 if r > 0.0 else 0.17


func _process_modification_with_delta(_delta: float) -> void:
	if not _listo or volante == null or not is_instance_valid(volante):
		return
	var sk := get_skeleton()
	var a_esqueleto := sk.global_transform.affine_inverse()
	var padre := volante.get_parent_node_3d()
	var base_global: Basis = (padre.global_basis if padre else Basis()) * _base_volante
	var eje := base_global.y.normalized()
	var centro := volante.global_position
	# giro actual del volante respecto a su posición recta (con signo, sobre su eje)
	var actual := volante.global_basis.orthonormalized()
	var delta_rot := actual * base_global.orthonormalized().inverse()
	var giro := 0.0
	if camioneta and danos and "input_volante" in camioneta and "giro_visual_volante" in danos:
		giro = float(camioneta.input_volante) * float(danos.giro_visual_volante)
	else:
		var q := delta_rot.get_rotation_quaternion()
		giro = q.get_angle() * (1.0 if q.get_axis().dot(eje) >= 0.0 else -1.0)
	giro = clampf(giro, -deg_to_rad(giro_max_manos), deg_to_rad(giro_max_manos))
	# "izquierda" del conductor proyectada en el plano del volante
	var izq := sk.global_basis.x.normalized()
	izq = (izq - eje * izq.dot(eje)).normalized()
	for lado in _huesos:
		var s := 1.0 if lado == "L" else -1.0
		var dir := Basis(eje, giro) * (izq * s)
		var agarre := centro + dir * radio
		var ids: Array = _huesos[lado]
		var hombro := sk.global_transform * sk.get_bone_global_pose(ids[0]).origin
		var muneca := agarre + (hombro - agarre).normalized() * distancia_muneca
		var codo_g := sk.global_basis * Vector3(codo_hacia.x * s, codo_hacia.y, codo_hacia.z)
		_resolver_brazo(sk, ids, a_esqueleto * muneca, (sk.global_basis.inverse() * codo_g).normalized(), a_esqueleto * agarre)


## IK analítica de dos huesos en espacio del esqueleto.
func _resolver_brazo(sk: Skeleton3D, ids: Array, objetivo: Vector3, polo: Vector3, agarre: Vector3) -> void:
	var g_sup := sk.get_bone_global_pose(ids[0])
	var g_inf := sk.get_bone_global_pose(ids[1])
	var g_mano := sk.get_bone_global_pose(ids[2])
	var a := g_sup.origin
	var b := g_inf.origin
	var c := g_mano.origin
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var hacia := objetivo - a
	var d := clampf(hacia.length(), 0.01, (l1 + l2) * 0.999)
	var dir := hacia.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var pol := polo - dir * polo.dot(dir)
	if pol.length() < 0.001:
		pol = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
	pol = pol.normalized()
	var codo := a + dir * (cos_a * l1) + pol * (sqrt(1.0 - cos_a * cos_a) * l1)
	# brazo
	g_sup.basis = Basis(Quaternion((b - a).normalized(), (codo - a).normalized())) * g_sup.basis
	sk.set_bone_global_pose(ids[0], g_sup)
	# antebrazo
	g_inf = sk.get_bone_global_pose(ids[1])
	var b2 := g_inf.origin
	var c2 := sk.get_bone_global_pose(ids[2]).origin
	var meta := a + dir * d
	g_inf.basis = Basis(Quaternion((c2 - b2).normalized(), (meta - b2).normalized())) * g_inf.basis
	sk.set_bone_global_pose(ids[1], g_inf)
	# mano: apunta de la muñeca al aro, para que la palma quede sobre el volante
	g_mano = sk.get_bone_global_pose(ids[2])
	var punta := sk.get_bone_global_pose(ids[3]).origin
	var actual := (punta - g_mano.origin).normalized()
	var deseado := (agarre - g_mano.origin).normalized()
	if actual.length() > 0.5 and deseado.length() > 0.5:
		g_mano.basis = Basis(Quaternion(actual, deseado)) * g_mano.basis
		sk.set_bone_global_pose(ids[2], g_mano)

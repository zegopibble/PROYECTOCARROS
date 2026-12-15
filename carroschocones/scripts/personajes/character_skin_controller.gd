class_name CharacterSkinController
extends Node3D
## Controlador del personaje base modular (PersonajeBase.tscn).
##
## Un solo esqueleto y animaciones compartidas; las skins (SkinData) cambian:
##   - materiales/colores por ranura (pelaje, cara, manos...)
##   - rasgos de especie (Orejas_Mono, Orejas_Mapache, Cola_Mapache...)
##   - accesorios en los sockets (Socket_Sombrero, Socket_Cara, Socket_Torso, Socket_Cola)
## Además activa el accesorio del rol del asiento y el modo primera persona local,
## y mueve la boca cuando el personaje habla (micrófono, audio de voz o valor externo).

const SkinDataScript := preload("res://scripts/personajes/skin_data.gd")
const ColaReboteScript := preload("res://scripts/personajes/cola_rebote.gd")
const DedosManoScript := preload("res://scripts/personajes/dedos_mano.gd")
const MiradaCabezaScript := preload("res://scripts/personajes/mirada_cabeza.gd")

signal skin_aplicada(skin: Resource)
signal empezo_a_hablar
signal dejo_de_hablar

enum Rol { NINGUNO, CONDUCTOR, PEDALES, MAPA }

const ACCESORIO_ROL := {
	Rol.CONDUCTOR: "Rol_VendaOjos",
	Rol.PEDALES: "Rol_Audifonos",
	Rol.MAPA: "Rol_CintaBoca",
}
const ANIMACION_ROL := {
	Rol.NINGUNO: "Idle_Sentado",
	Rol.CONDUCTOR: "Idle_Sentado",   # las manos van al volante real (manos_volante.gd)
	Rol.PEDALES: "Idle_Sentado",
	Rol.MAPA: "Idle_Sentado",
}
## Hacia dónde se acomoda la cola en cada asiento (+1 izquierda/puerta del conductor, -1 derecha).
const LADO_COLA := {Rol.NINGUNO: 0.0, Rol.CONDUCTOR: 1.0, Rol.PEDALES: 0.0, Rol.MAPA: -1.0}
## Socket -> hueso (se usa si el .glb no trae el socket ya montado).
const SOCKETS := {
	"Socket_Sombrero": ["Craneo", Vector3(0, 0.758, 0)],
	"Socket_Orejas": ["Craneo", Vector3(0, 0.748, 0)],
	"Socket_Cara": ["Craneo", Vector3(0, 0.627, 0.166)],
	"Socket_Torso": ["Tronco", Vector3(0, 0.33, 0.18)],
	"Socket_Cola": ["Tronco", Vector3(0, 0.19, -0.15)],
}
## Todo lo que se oculta (queda solo su sombra) en primera persona.
const MALLAS_CABEZA := ["Cabeza", "Ojos", "Cejas", "Boca", "Orejas_Mono", "Orejas_Mapache",
	"Rol_VendaOjos", "Rol_Audifonos", "Rol_CintaBoca"]
const SOCKETS_CABEZA := ["Socket_Sombrero", "Socket_Orejas", "Socket_Cara"]
## Formas (shape keys de Blender -> blend shapes) que mueven la boca.
const FORMA_ABIERTA := "Boca_Abierta"   # "a/o": baja la mandíbula y asoma la lengua
const FORMA_ANCHA := "Boca_Ancha"       # "e/i": boca estirada a los lados
const FORMA_CINTA := "Cinta_Bulto"      # el del mapa "habla" bajo la cinta: mmmph
## Todas las formas de la cara (shape keys exportadas desde Blender).
const FORMAS_CARA := ["Boca_Abierta", "Boca_Ancha", "Boca_Sonrisa", "Boca_Triste", "Boca_O", "Cinta_Bulto",
	"Ojos_Cerrados", "Ojos_Felices", "Ojos_Grandes", "Ojos_Enojados", "Ojos_Tristes",
	"Cejas_Enojadas", "Cejas_Tristes", "Cejas_Arriba"]
## Expresiones: peso de cada forma. "neutral" es la cara base (boca de línea, sin formas).
const EXPRESIONES := {
	"neutral": {},   # la cara base del boceto: ojitos de punto y boca de línea
	"feliz": {"Boca_Sonrisa": 1.0},
	"contento": {"Ojos_Felices": 1.0, "Boca_Sonrisa": 1.0},
	"concentrado": {"Ojos_Enojados": 0.35, "Cejas_Enojadas": 0.6},
	"enojado": {"Ojos_Enojados": 1.0, "Cejas_Enojadas": 1.0, "Boca_Triste": 0.8},
	"triste": {"Ojos_Tristes": 1.0, "Cejas_Tristes": 1.0, "Boca_Triste": 1.0},
	"sorprendido": {"Ojos_Grandes": 1.0, "Cejas_Arriba": 1.0, "Boca_O": 0.8},
	"asustado": {"Ojos_Grandes": 0.9, "Cejas_Tristes": 1.0, "Boca_O": 1.0},
	"aburrido": {"Ojos_Cerrados": 0.45, "Cejas_Tristes": 0.3},
}

## Humor automático por rol: expresión -> qué tan seguido sale.
const HUMOR_ROL := {
	Rol.NINGUNO: {"feliz": 3.0, "neutral": 2.0, "contento": 1.5, "sorprendido": 0.4, "aburrido": 0.6},
	Rol.CONDUCTOR: {"concentrado": 3.0, "neutral": 2.0, "enojado": 1.0, "feliz": 1.0, "sorprendido": 0.6},
	Rol.PEDALES: {"neutral": 2.5, "feliz": 2.0, "aburrido": 1.5, "contento": 1.0, "sorprendido": 0.5},
	Rol.MAPA: {"neutral": 2.0, "feliz": 2.0, "contento": 1.0, "aburrido": 1.0, "triste": 0.5, "enojado": 0.4},
}

@export var skin: SkinDataScript:
	set(v):
		skin = v
		if _listo:
			_aplicar_skin(v)
@export var rol: Rol = Rol.NINGUNO:
	set(v):
		rol = v
		if _listo:
			_aplicar_rol(v)
@export var primera_persona_local := false:
	set(v):
		primera_persona_local = v
		if _listo:
			_aplicar_primera_persona(v)
@export var animar_por_rol := true
@export var usar_contorno := true
@export var shader_pelaje: Shader = preload("res://materiales/pelaje.gdshader")
@export var shader_contorno: Shader = preload("res://materiales/contorno.gdshader")
@export_group("Voz y boca")
## Mover la boca con la voz.
@export var mover_boca := true
## Volumen (magnitud) por debajo del cual se considera silencio.
@export var voz_umbral := 0.004
## Cuánto abre la boca por cada unidad de volumen arriba del umbral.
@export var voz_ganancia := 22.0
## Qué tan rápido abre (ataque) y cierra (liberación) la boca.
@export var voz_ataque := 28.0
@export var voz_liberacion := 11.0
## Apertura máxima (1 = la forma completa de Blender).
@export_range(0.0, 1.5) var apertura_max := 1.0
@export_group("Expresiones")
## Cambia solo de expresión cada cierto tiempo según su rol (apagado: son jugadores, no NPCs;
## la cara cambia por eventos como chocar o hablar, o con set_expresion()).
@export var humor_automatico := false
@export var segundos_entre_humores := Vector2(4.0, 9.0)
## Parpadea solo cada cierto tiempo.
@export var parpadear := true
@export var segundos_entre_parpadeos := Vector2(1.8, 5.0)
## Qué tan rápido pasa de una expresión a otra.
@export var velocidad_expresion := 7.0

var modelo: Node3D
var esqueleto: Skeleton3D
var animador: AnimationPlayer
var cola: ColaReboteScript
var dedos: DedosManoScript
var mirada: MiradaCabezaScript
var mallas := {}            # nombre -> MeshInstance3D
var sockets := {}           # nombre -> Node3D (punto de anclaje dentro de un BoneAttachment3D)
var _ranuras := {}          # MeshInstance3D -> PackedStringArray (ranura de cada superficie)
var _accesorios := {}       # socket -> Node3D equipado
var _cache_materiales := {} # "ranura|color|peludo" -> Material
var _contorno: ShaderMaterial
var _listo := false
# voz
var hablando := false
var _formas := {}            # nombre de forma -> [[MeshInstance3D, índice], ...]
var _voz_externa := -1.0     # >= 0: volumen que manda el código (p. ej. el chat de voz en red)
var _voz_env := 0.0          # apertura suavizada 0..1
var _voz_tono := 0.3         # 0 = "a" (abierta), 1 = "e/i" (ancha)
var _tono_obj := 0.3
var _bus_voz := ""
var _analizador: AudioEffectSpectrumAnalyzerInstance
var _microfono: AudioStreamPlayer
var _parloteo := false
var _parloteo_restante := 0.0
var _silaba_t := 0.0
var _silaba_obj := 0.0
# expresiones
var expresion := "neutral"
var _pesos := {}             # forma -> peso actual de la expresión (suavizado)
var _expresion_fija := false
var _expresion_restante := 0.0
var _prox_humor := 0.0
var _prox_parpadeo := 0.0
var _parpadeo_t := -1.0      # >= 0 mientras parpadea
var _doble_parpadeo := false


func _ready() -> void:
	modelo = get_node_or_null("Modelo")
	assert(modelo != null, "PersonajeBase necesita el hijo 'Modelo' (personaje_base.glb)")
	var esq := modelo.find_children("*", "Skeleton3D", true, false)
	assert(esq.size() > 0, "El modelo no tiene Skeleton3D")
	esqueleto = esq[0]
	var anims := modelo.find_children("*", "AnimationPlayer", true, false)
	animador = anims[0] if anims.size() > 0 else null
	if usar_contorno and shader_contorno:
		_contorno = ShaderMaterial.new()
		_contorno.shader = shader_contorno
		_contorno.set_shader_parameter("grosor", 0.006)
	for n in esqueleto.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mallas[String(mi.name)] = mi
		var r := PackedStringArray()
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			r.append(m.resource_name if m else "")
		_ranuras[mi] = r
	_preparar_sockets()
	_preparar_animaciones()
	_buscar_formas()
	_prox_parpadeo = randf_range(0.3, segundos_entre_parpadeos.y)
	cola = ColaReboteScript.new()
	cola.name = "ColaRebote"
	esqueleto.add_child(cola)
	dedos = DedosManoScript.new()
	dedos.name = "DedosMano"
	esqueleto.add_child(dedos)
	mirada = MiradaCabezaScript.new()
	mirada.name = "MiradaCabeza"
	esqueleto.add_child(mirada)
	_listo = true
	_aplicar_skin(skin)
	_aplicar_rol(rol)
	_aplicar_primera_persona(primera_persona_local)


# ================================================================= skins
## Cambia de skin (equivale a asignar la propiedad "skin").
func aplicar_skin(s: SkinDataScript) -> void:
	skin = s


func _aplicar_skin(s: SkinDataScript) -> void:
	if s == null:
		return
	# rasgos de especie
	for nombre in s.mallas_ocultas:
		_visible(nombre, false)
	for nombre in s.mallas_visibles:
		_visible(nombre, true)
	# materiales por ranura
	for mi in _ranuras:
		var r: PackedStringArray = _ranuras[mi]
		for i in r.size():
			var ranura := r[i]
			var mat: Material = null
			if s.materiales.has(ranura):
				mat = s.materiales[ranura]
			elif s.colores.has(ranura):
				mat = _material_para(ranura, s.colores[ranura], ranura in s.ranuras_peludas, s.intensidad_pelaje)
			(mi as MeshInstance3D).set_surface_override_material(i, mat)
	# accesorios de la skin
	for socket in _accesorios.keys():
		quitar_accesorio(socket)
	for socket in s.accesorios:
		if s.accesorios[socket] is PackedScene:
			equipar_accesorio(socket, s.accesorios[socket])
	_aplicar_primera_persona(primera_persona_local)
	skin_aplicada.emit(s)


func _material_para(ranura: String, color: Color, peludo: bool, intensidad: float) -> Material:
	var clave := "%s|%s|%s|%.2f" % [ranura, color.to_html(), peludo, intensidad]
	if _cache_materiales.has(clave):
		return _cache_materiales[clave]
	var mat: Material
	if peludo and shader_pelaje:
		var sm := ShaderMaterial.new()
		sm.shader = shader_pelaje
		sm.set_shader_parameter("color", color)
		sm.set_shader_parameter("intensidad_pelaje", intensidad)
		mat = sm
	else:
		var st := StandardMaterial3D.new()
		st.albedo_color = color
		st.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		st.specular_mode = BaseMaterial3D.SPECULAR_TOON
		st.roughness = 0.25 if ranura.begins_with("Ojo") or ranura == "Skin_Nariz" else 0.85
		mat = st
	if _contorno and not ranura.begins_with("Ojo"):
		mat.next_pass = _contorno
	_cache_materiales[clave] = mat
	return mat


func _visible(nombre: String, v: bool) -> void:
	if mallas.has(nombre):
		(mallas[nombre] as Node3D).visible = v


## Muestra u oculta un rasgo de especie a mano (p. ej. probar orejas de mono en un mapache).
func set_rasgo(nombre: String, visible_rasgo: bool) -> void:
	_visible(nombre, visible_rasgo)


# ================================================================= sockets y accesorios
func _preparar_sockets() -> void:
	for nombre in SOCKETS:
		# si el .glb ya lo trae (empty emparentado al hueso -> BoneAttachment3D), se usa ese
		var existente := modelo.find_child(nombre, true, false) as Node3D
		if existente:
			sockets[nombre] = existente
			continue
		var hueso: String = SOCKETS[nombre][0]
		var ba := BoneAttachment3D.new()
		ba.name = "BA_" + nombre
		ba.bone_name = hueso
		esqueleto.add_child(ba)
		var punto := Node3D.new()
		punto.name = nombre
		ba.add_child(punto)
		var idx := esqueleto.find_bone(hueso)
		var rest := esqueleto.get_bone_global_rest(idx)
		punto.transform = Transform3D(Basis(), rest.affine_inverse() * (SOCKETS[nombre][1] as Vector3))
		sockets[nombre] = punto


## Instancia una escena en un socket (reemplaza lo que hubiera).
func equipar_accesorio(socket: String, escena: PackedScene) -> Node3D:
	if escena == null:
		return null
	return equipar_nodo(socket, escena.instantiate() as Node3D)


## Igual que equipar_accesorio pero con un nodo ya creado.
func equipar_nodo(socket: String, nodo: Node3D) -> Node3D:
	if not sockets.has(socket) or nodo == null:
		push_warning("Socket desconocido: %s" % socket)
		return null
	quitar_accesorio(socket)
	(sockets[socket] as Node3D).add_child(nodo)
	_accesorios[socket] = nodo
	if socket in SOCKETS_CABEZA:
		_sombra_recursiva(nodo, primera_persona_local)
	return nodo


func quitar_accesorio(socket: String) -> void:
	if _accesorios.has(socket):
		var n: Node = _accesorios[socket]
		if is_instance_valid(n):
			n.queue_free()
		_accesorios.erase(socket)


# ================================================================= roles
## Activa el accesorio y la animación del asiento: CONDUCTOR, PEDALES o MAPA.
func set_rol(r: Rol) -> void:
	rol = r


func _aplicar_rol(r: Rol) -> void:
	for clave in ACCESORIO_ROL:
		_visible(ACCESORIO_ROL[clave], false)
	if ACCESORIO_ROL.has(r):
		_visible(ACCESORIO_ROL[r], true)
	# con la cinta puesta no se ve la boca (si no, la lengua se asoma)
	_visible("Boca", r != Rol.MAPA)
	if cola:
		cola.lado = LADO_COLA.get(r, 0.0)
	if animar_por_rol:
		reproducir(ANIMACION_ROL.get(r, "Idle_Sentado"))
		# que los tres no respiren y volteen al mismo tiempo
		if animador and animador.current_animation != "":
			animador.seek(randf() * animador.current_animation_length, true)
	_prox_humor = 0.0


## Atajo para código que usa los nombres en texto ("CONDUCTOR", "PEDALES", "MAPA").
func set_rol_por_nombre(nombre: String) -> void:
	set_rol(Rol.get(nombre.to_upper(), Rol.NINGUNO))


# ================================================================= primera persona
## Para el jugador local: la cabeza, las orejas y lo que lleve en la cabeza dejan de verse
## pero siguen proyectando sombra; los brazos y manos quedan visibles.
func set_local_first_person(activo: bool) -> void:
	primera_persona_local = activo


func _aplicar_primera_persona(activo: bool) -> void:
	for nombre in MALLAS_CABEZA:
		if mallas.has(nombre):
			(mallas[nombre] as GeometryInstance3D).cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if activo else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for socket in SOCKETS_CABEZA:
		if _accesorios.has(socket):
			_sombra_recursiva(_accesorios[socket], activo)


func _sombra_recursiva(nodo: Node, solo_sombra: bool) -> void:
	for n in [nodo] + nodo.find_children("*", "GeometryInstance3D", true, false):
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if solo_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# ================================================================= voz y boca
func _buscar_formas() -> void:
	for nombre in FORMAS_CARA:
		var lista := []
		for n in mallas:
			var mi: MeshInstance3D = mallas[n]
			var i := mi.find_blend_shape_by_name(nombre)
			if i >= 0:
				lista.append([mi, i])
		_formas[nombre] = lista


func _poner_forma(nombre: String, valor: float) -> void:
	for par in _formas.get(nombre, []):
		(par[0] as MeshInstance3D).set_blend_shape_value(par[1], valor)


## Volumen de voz que viene de fuera (0..1), p. ej. el chat de voz de otro jugador por red.
## Pasa un número negativo para volver a usar el micrófono / audio conectado.
func set_volumen_voz(volumen: float) -> void:
	_voz_externa = volumen


## Mueve la boca con lo que suene en este reproductor (AudioStreamPlayer, 2D o 3D):
## una línea de diálogo, la voz que llega por red, etc. Se sigue escuchando normal.
func escuchar_audio(reproductor: Node) -> void:
	if reproductor == null or not "bus" in reproductor:
		return
	reproductor.bus = _crear_bus_voz(false)


## Usa el micrófono de esta PC para mover la boca (jugador local). No se reproduce por las bocinas.
## Requiere audio/driver/enable_input = true en el proyecto (ya está activado).
func usar_microfono(activo: bool) -> void:
	if activo:
		if _microfono == null:
			_microfono = AudioStreamPlayer.new()
			_microfono.name = "Microfono"
			_microfono.stream = AudioStreamMicrophone.new()
			add_child(_microfono)
		_microfono.bus = _crear_bus_voz(true)
		if not _microfono.playing:
			_microfono.play()
	elif _microfono:
		_microfono.stop()


func usando_microfono() -> bool:
	return _microfono != null and _microfono.playing


## Habla "de mentiritas" (sílabas al azar): para probar, para NPCs o mientras se mantiene
## presionada la tecla de hablar. Con segundos <= 0 sigue hasta llamar parlotear_detener().
func parlotear(segundos := 0.0) -> void:
	_parloteo = segundos <= 0.0
	_parloteo_restante = maxf(segundos, 0.0)


func parlotear_detener() -> void:
	_parloteo = false
	_parloteo_restante = 0.0


func _crear_bus_voz(silenciar: bool) -> String:
	if _bus_voz == "":
		_bus_voz = "Voz_%d" % get_instance_id()
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, _bus_voz)
		AudioServer.set_bus_send(i, "Master")
		var fx := AudioEffectSpectrumAnalyzer.new()
		fx.buffer_length = 0.1
		fx.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_1024
		AudioServer.add_bus_effect(i, fx)
	var idx := AudioServer.get_bus_index(_bus_voz)
	# el volumen del bus se aplica después del analizador: el micrófono se mide pero no se oye
	AudioServer.set_bus_volume_db(idx, -80.0 if silenciar else 0.0)
	_analizador = AudioServer.get_bus_effect_instance(idx, 0) as AudioEffectSpectrumAnalyzerInstance
	return _bus_voz


func _exit_tree() -> void:
	if _bus_voz != "":
		var idx := AudioServer.get_bus_index(_bus_voz)
		if idx > 0:
			AudioServer.remove_bus(idx)
		_bus_voz = ""
		_analizador = null


func _process(delta: float) -> void:
	if not _listo:
		return
	# ---- voz
	var objetivo := _nivel_voz(delta) if mover_boca else 0.0
	var k := voz_ataque if objetivo > _voz_env else voz_liberacion
	_voz_env = lerpf(_voz_env, objetivo, 1.0 - exp(-k * delta))
	_voz_tono = lerpf(_voz_tono, _tono_obj, 1.0 - exp(-12.0 * delta))
	if not hablando and _voz_env > 0.12:
		hablando = true
		empezo_a_hablar.emit()
	elif hablando and _voz_env < 0.04:
		hablando = false
		dejo_de_hablar.emit()
	# ---- expresión (humor automático o la que se pidió)
	_actualizar_humor(delta)
	var meta: Dictionary = EXPRESIONES.get(expresion, {})
	var t := 1.0 - exp(-velocidad_expresion * delta)
	for forma in FORMAS_CARA:
		_pesos[forma] = lerpf(_pesos.get(forma, 0.0), meta.get(forma, 0.0), t)
	# ---- mezcla final: expresión + boca que habla + parpadeo
	var a := _voz_env * apertura_max
	var valores: Dictionary = _pesos.duplicate()
	valores["Boca_Abierta"] += a * (1.0 - 0.65 * _voz_tono)
	valores["Boca_Ancha"] += a * _voz_tono
	valores["Cinta_Bulto"] += a
	# al hablar, la boca triste/neutral se relaja para que se lea la apertura
	valores["Boca_Triste"] *= 1.0 - 0.5 * _voz_env
	valores["Boca_Sonrisa"] *= 1.0 - 0.5 * _voz_env
	var p := _parpadeo(delta)
	if p > 0.0:
		valores["Ojos_Cerrados"] = maxf(valores["Ojos_Cerrados"], p)
		for f in ["Ojos_Grandes", "Ojos_Felices", "Ojos_Enojados", "Ojos_Tristes"]:
			valores[f] *= 1.0 - p
	for forma in valores:
		_poner_forma(forma, clampf(valores[forma], 0.0, 1.2))


# ================================================================= expresiones y parpadeo
## Pone una expresión: feliz, contento, neutral, concentrado, enojado, triste, sorprendido,
## asustado, aburrido. Con segundos > 0 dura eso y luego vuelve el humor automático;
## con segundos = 0 se queda fija hasta llamar soltar_expresion().
func set_expresion(nombre: String, segundos := 2.5) -> void:
	if not EXPRESIONES.has(nombre):
		push_warning("Expresión desconocida: %s" % nombre)
		return
	expresion = nombre
	_expresion_fija = segundos <= 0.0
	_expresion_restante = segundos


func soltar_expresion() -> void:
	_expresion_fija = false
	_expresion_restante = 0.0
	_prox_humor = 0.0


## Parpadeo inmediato (p. ej. al recibir un golpe).
func parpadear_ahora() -> void:
	_parpadeo_t = 0.0


func _actualizar_humor(delta: float) -> void:
	if _expresion_fija:
		return
	if _expresion_restante > 0.0:
		_expresion_restante -= delta
		if _expresion_restante > 0.0:
			return
		_prox_humor = 0.0
	if not humor_automatico:
		return
	_prox_humor -= delta
	if _prox_humor > 0.0:
		return
	var opciones: Dictionary = HUMOR_ROL.get(rol, HUMOR_ROL[Rol.NINGUNO])
	var total := 0.0
	for e in opciones:
		total += opciones[e]
	var r := randf() * total
	for e in opciones:
		r -= opciones[e]
		if r <= 0.0:
			expresion = e
			break
	_prox_humor = randf_range(segundos_entre_humores.x, segundos_entre_humores.y)
	# las caras "fuertes" duran menos
	if expresion in ["sorprendido", "enojado", "triste"]:
		_prox_humor *= 0.45


func _parpadeo(delta: float) -> float:
	if _parpadeo_t < 0.0:
		if not parpadear:
			return 0.0
		_prox_parpadeo -= delta
		if _prox_parpadeo > 0.0:
			return 0.0
		_parpadeo_t = 0.0
		_doble_parpadeo = randf() < 0.18
		_prox_parpadeo = randf_range(segundos_entre_parpadeos.x, segundos_entre_parpadeos.y)
	_parpadeo_t += delta
	var cierra := 0.05
	var abre := 0.07
	if _parpadeo_t < cierra:
		return _parpadeo_t / cierra
	if _parpadeo_t < cierra + abre:
		return 1.0 - (_parpadeo_t - cierra) / abre
	_parpadeo_t = -1.0
	if _doble_parpadeo:
		_doble_parpadeo = false
		_prox_parpadeo = 0.08
	return 0.0


func _nivel_voz(delta: float) -> float:
	var n := 0.0
	if _voz_externa >= 0.0:
		n = clampf(_voz_externa, 0.0, 1.0)
	elif _analizador:
		var graves := _analizador.get_magnitude_for_frequency_range(85.0, 1000.0).length()
		var agudos := _analizador.get_magnitude_for_frequency_range(1800.0, 5500.0).length()
		var total := graves + agudos
		n = clampf((total - voz_umbral) * voz_ganancia, 0.0, 1.0)
		if total > voz_umbral:
			# más agudos = vocales "e/i" (boca ancha); más graves = "a/o" (boca abierta)
			_tono_obj = clampf(agudos / total * 3.0, 0.0, 1.0)
	if _parloteo or _parloteo_restante > 0.0:
		_parloteo_restante = maxf(_parloteo_restante - delta, 0.0)
		_silaba_t -= delta
		if _silaba_t <= 0.0:
			_silaba_t = randf_range(0.08, 0.19)
			_silaba_obj = 0.0 if randf() < 0.22 else randf_range(0.45, 1.0)
			_tono_obj = randf()
		n = maxf(n, _silaba_obj)
	return n

# ================================================================= animaciones
func _preparar_animaciones() -> void:
	if animador == null:
		return
	for nombre in animador.get_animation_list():
		var a := animador.get_animation(nombre)
		if a:
			a.loop_mode = Animation.LOOP_LINEAR


## Reproduce una de las animaciones compartidas: Idle_Sentado (solo respira) o Panico (choques).
## Son pocas a propósito: cada personaje lo controla un jugador, no son NPCs.
func reproducir(nombre: String, mezcla := 0.25) -> void:
	if animador == null:
		return
	var real := _buscar_animacion(nombre)
	if real != "":
		animador.play(real, mezcla)


func _buscar_animacion(nombre: String) -> String:
	for a in animador.get_animation_list():
		if a == nombre or a.ends_with("/" + nombre):
			return a
	return ""


## Reacción a un choque: pánico un rato y luego regresa a la animación del rol.
func panico(segundos := 1.5) -> void:
	set_expresion("asustado", segundos + 0.6)
	parpadear_ahora()
	reproducir("Panico", 0.1)
	var antes: Dictionary = dedos.gesto.duplicate() if dedos else {}
	if dedos:
		dedos.set_gesto("ambas", "abierta")
	await get_tree().create_timer(segundos).timeout
	if is_instance_valid(self):
		reproducir(ANIMACION_ROL.get(rol, "Idle_Sentado"))
		for l in antes:
			dedos.set_gesto(l, antes[l])


# ================================================================= mirada
## Hacia dónde mira el jugador (radianes): yaw + = a su izquierda, pitch + = arriba.
## La cabeza lo sigue (con límite) para que los demás vean a dónde voltea. En red, manda estos dos números.
func set_mirada(yaw: float, pitch: float) -> void:
	if mirada:
		mirada.yaw = yaw
		mirada.pitch = pitch


# ================================================================= manos (gestos para emotes)
## Gesto de los dedos en una mano ("L" izquierda, "R" derecha) o en las dos ("ambas"):
## abierta, relajada, puno, agarrar, senalar, pulgar_arriba, paz, rock, ok, saludo.
func set_gesto_mano(lado: String, gesto: String) -> void:
	if dedos:
		dedos.set_gesto(lado, gesto)


## Control fino de los dedos: cierre 0..1 de pulgar, índice, medio, anular y meñique.
func set_dedos(lado: String, cierre: Array) -> void:
	if dedos:
		dedos.set_cierre(lado, cierre)

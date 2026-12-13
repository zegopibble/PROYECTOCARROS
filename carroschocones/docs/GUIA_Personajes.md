# Personaje base modular y skins

Todos los personajes comparten **un solo esqueleto y las mismas animaciones**, como en Overcooked. Cada skin solo cambia colores y materiales, rasgos de especie y accesorios. La primera skin es `skin_mapache`.

## Archivos

| Archivo | Qué es |
|---|---|
| `blender/personaje_base.blend` | fuente de Blender (escena "Personaje") |
| `personajes/personaje_base.glb` | modelo exportado: esqueleto, mallas, sockets y 4 animaciones |
| `personajes/PersonajeBase.tscn` | escena lista para usar (`skin_mapache` aplicada por defecto) |
| `personajes/skins/skin_mapache.tres` | la skin del mapache (`SkinData`) |
| `scripts/personajes/skin_data.gd` | recurso `SkinData` |
| `scripts/personajes/character_skin_controller.gd` | controlador: skins, sockets, roles, primera persona y animaciones |
| `scripts/personajes/tripulacion.gd` | sienta a los 3 personajes en la camioneta, cámaras en los ojos, pánico al chocar, teclas de voz |
| `scripts/personajes/manos_volante.gd` | IK: las manos del conductor siguen el aro del volante |
| `scripts/personajes/pies_pedales.gd` | IK: los pies del de pedales van sobre el freno y el acelerador |
| `scripts/personajes/cola_rebote.gd` | `SkeletonModifier3D`: acomoda la cola en el asiento y la hace rebotar |
| `materiales/pelaje.gdshader` | sombreado cel con vetas de pelo y borde de luz |
| `pruebas/prueba_personaje.tscn` | prueba automática con capturas en `pruebas/capturas/` |
| `pruebas/prueba_expresiones.tscn` | prueba de expresiones, parpadeo y manos en el volante |
| `pruebas/prueba_voz.tscn` | prueba de la tripulación en la camioneta y de la boca que habla |

## Medidas (pensadas para la camioneta)

- **Estatura:** 1.18 m de pie con orejas. La cabeza es grande y facetada (48 cm de ancho), el cuerpo chico y las manos grandes, con 5 dedos (pulgar + 4).
- **Origen:** está en el piso bajo el asiento. Sentado, las pompas quedan a 32 cm, la altura del cojín.
- **Posición en la camioneta** (coordenadas de Godot, relativas a la camioneta):

  | Asiento | Posición |
  |---|---|
  | Conductor | `(0.5, 0.70, -0.20)` (en la orilla del asiento, para alcanzar el volante) |
  | Pedales | `(0, 0.59, 0.13)` (adelantado para que los pies alcancen los pedales) |
  | Mapa | `(-0.5, 0.70, -0.20)` |

- **Espacio libre:** sentado, la punta de las orejas de mapache queda ~10 cm debajo del techo.

## Mallas (todas en el mismo esqueleto)

`Cabeza`, `Ojos`, `Cejas`, `Boca`, `Torso_Piernas`, `Brazos_Manos`, `Orejas_Mono`, `Orejas_Mapache`, `Cola_Mapache`, `Rol_VendaOjos`, `Rol_Audifonos`, `Rol_CintaBoca`.

**Ranuras de material:** el nombre del material en Blender es la "ranura" que usa `SkinData`.
- Pelaje y piel: `Skin_Primario`, `Skin_Secundario`, `Skin_Hocico`, `Skin_Antifaz`, `Skin_Nariz`, `Skin_Patas`, `Skin_Oreja_Interior`, `Skin_Cola_A`, `Skin_Cola_B`.
- Ojos y boca: `Ojo_Blanco`, `Ojo_Pupila`, `Boca_Interior`, `Lengua`.
- Accesorios de rol: `Rol_*`. Esos se quedan con su material original.

## Esqueleto y sockets

- **Huesos:** `Raiz`, `Cadera`, `Columna`, `Pecho`, `Cuello`, `Craneo`, brazos (`Brazo_Sup/Inf`, `Mano`, `Dedos` _L/_R), piernas (`Pierna_Sup/Inf`, `Pie` _L/_R) y `Cola_1` + `Cola_2` (el segundo es el del rebote).
- **Sockets:** en Blender son empties emparentados a huesos y Godot los importa dentro de `BoneAttachment3D`:

  | Socket | Hueso |
  |---|---|
  | `Socket_Sombrero` | `Craneo` (coronilla) |
  | `Socket_Cara` | `Craneo` (frente de los ojos) |
  | `Socket_Torso` | `Pecho` |
  | `Socket_Cola` | `Cadera` |

  Si algún modelo futuro no los trae, el controlador crea el `BoneAttachment3D` solo.

## Animaciones

| Animación | Uso |
|---|---|
| `Idle_Sentado` | manos en los muslos, respira y mira alrededor (rol de pedales) |
| `Conduciendo` | manos a las 9 y 3 del volante, gira exagerado |
| `Navegante` | una mano en el mapa y la otra haciendo señas por la ventana |
| `Panico` | manos a la cabeza, temblando y pataleando |

Se hicieron con IK hacia el volante y el mapa reales de la camioneta y luego se hornearon a fotogramas.

## Uso desde código

```gdscript
var p := preload("res://personajes/PersonajeBase.tscn").instantiate()
camioneta.add_child(p)
p.position = Vector3(0.5, 0.70, -0.20)

p.set_rol(p.Rol.CONDUCTOR)          # venda + animación Conduciendo + cola hacia la puerta
p.set_local_first_person(true)      # jugador local: cabeza/orejas/accesorios de cabeza solo proyectan sombra
p.aplicar_skin(load("res://personajes/skins/skin_mapache.tres"))
p.equipar_accesorio("Socket_Sombrero", preload("res://accesorios/gorra.tscn"))
p.quitar_accesorio("Socket_Sombrero")
p.set_rasgo("Orejas_Mono", true)    # encender/apagar un rasgo a mano
p.panico(1.5)                       # reacción a un choque y vuelve a la animación del rol
```

**Cola por rol:** la del conductor va hacia la puerta, la del mapa hacia su ventana y la de pedales levantada atrás. Rebota con los frenazos y los choques (`ColaRebote`).

## Crear una skin nueva

1. En Godot: clic derecho → **Nuevo recurso → SkinData**, o duplica `skin_mapache.tres`.
2. En `colores`, pon el color de cada ranura. Si quieres un material propio, ponlo en `materiales`, que tiene prioridad.
3. En `ranuras_peludas`, lista las ranuras que llevan el shader de pelaje.
4. En `mallas_visibles` / `mallas_ocultas`, elige los rasgos de especie. Por ejemplo, el mono lleva `Orejas_Mono` y oculta `Orejas_Mapache` y `Cola_Mapache`.
5. En `accesorios`, pon socket → escena, si la skin trae sombrero, lentes, etc.

**Una especie nueva** (por ejemplo orejas de gato o cola de zorro): se modela en Blender como otra malla pesada al hueso `Craneo` (o a `Cola_1/2`), con las mismas ranuras de material, y la skin la enciende con `mallas_visibles`.

## Tripulación en la camioneta

`camioneta.tscn` trae el nodo **Tripulacion** (`tripulacion.gd`), así que en `pista_prueba` ya van sentados los 3 mapaches.
- **Cámaras de cabina:** `CAM_Conductor`, `CAM_Pedales` y `CAM_Mapa` se colocan a la altura de los ojos de cada uno. Siguen un poco el movimiento de la cabeza (`seguir_cabeza`) y se ajustan con `ajuste_camara` y con la `inclinacion_*` de cada rol.
- **Primera persona:** al cambiar de cámara con **C**, el personaje de esa cámara pasa a primera persona automáticamente.
- **Choques:** con una abolladura fuerte, los 3 entran en pánico.
- **Skin por asiento:** `skin_conductor`, `skin_pedales`, `skin_mapa` (opcionales).

## Boca que habla

La malla `Boca` tiene dos formas, `Boca_Abierta` ("a/o") y `Boca_Ancha` ("e/i"), y `Rol_CintaBoca` tiene `Cinta_Bulto`: el del mapa no puede hablar, así que la cinta se infla cuando intenta.

El controlador mide el volumen de la voz y elige la forma según el tono: los agudos estiran la boca y los graves la abren.

```gdscript
p.usar_microfono(true)          # jugador local: el micrófono mueve su boca (no se oye por las bocinas)
p.escuchar_audio($VozJugador2)  # un AudioStreamPlayer/3D (voz por red, diálogo): la boca sigue lo que suena
p.set_volumen_voz(0.8)          # o mandar el volumen directo (0..1); -1 para soltarlo
p.parlotear(2.0)                # sílabas de mentiritas (pruebas, NPCs)
p.empezo_a_hablar.connect(...)  # señales empezo_a_hablar / dejo_de_hablar
```

**Ajustes en el inspector** (grupo *Voz y boca*): `voz_umbral` (silencio), `voz_ganancia` (sensibilidad), `voz_ataque` / `voz_liberacion` y `apertura_max`.

**Teclas de prueba en la pista:**

| Tecla | Acción |
|---|---|
| **T** (mantener) | habla el jugador local |
| **M** | micrófono on/off |
| **J** | cambiar quién es el jugador local (conductor → pedales → mapa) |

Para el micrófono, el proyecto tiene activado `audio/driver/enable_input`.

## Expresiones y parpadeo

Formas de la cara (shape keys en Blender):
- **Ojos:** `Ojos_Cerrados`, `Ojos_Felices`, `Ojos_Grandes`, `Ojos_Enojados`, `Ojos_Tristes`.
- **Cejas** (malla nueva, oscura, sobre las manchas blancas): `Cejas_Enojadas`, `Cejas_Tristes`, `Cejas_Arriba`.
- **Boca:** `Boca_Neutral`, `Boca_Triste`, `Boca_O`, además de `Boca_Abierta` y `Boca_Ancha`, que usa la voz.

Expresiones disponibles: `feliz` (la sonrisa base), `contento` (ojos ^ ^), `neutral`, `concentrado`, `enojado`, `triste`, `sorprendido`, `asustado` y `aburrido`.

```gdscript
p.set_expresion("enojado", 2.0)   # 2 s y luego vuelve el humor automático
p.set_expresion("triste", 0)      # fija hasta llamar soltar_expresion()
p.soltar_expresion()
p.parpadear_ahora()
```

- **Humor automático:** cada 4–9 s cada uno cambia de cara según su rol. El conductor suele ir concentrado, el de pedales a veces se aburre y el del mapa se alegra o se enoja. Se apaga con `humor_automatico`.
- **Parpadeo:** solo, cada 1.8–5 s, a veces doble (`parpadear`, `segundos_entre_parpadeos`).
- **Pánico:** al chocar ponen cara de asustados.
- **Voz:** al hablar, la boca se abre encima de la expresión que tengan.
- **Pedales y mapa:** solo esperan sentados (`Idle_Sentado`), cada uno con su propio ritmo para que no se muevan igual. La animación `Navegante` sigue disponible con `reproducir("Navegante")`.

## Manos en el volante

`manos_volante.gd` es un `SkeletonModifier3D` que `Tripulacion` le agrega al conductor (`manos_en_volante`). Cada frame calcula los agarres a las 9 y a las 3 sobre el aro del volante, ya girado, y resuelve el brazo con IK de dos huesos. Los codos se doblan hacia afuera y la palma apunta al aro.

El volante visual da más de media vuelta, así que las manos lo siguen hasta `giro_max_manos` (120°) para que los brazos no se crucen de más.

Ajustes: `radio` (0 = se toma de la malla), `distancia_muneca` y `codo_hacia`.

## Pies en los pedales y primera persona

- **Pies en los pedales:** el de pedales va sentado en la banca de en medio con los pies sobre los pedales (`pies_pedales.gd`): el izquierdo en el freno y el derecho en el acelerador. Los pies bajan cuando se pisa cada pedal y las piernas ya no atraviesan la banca. Se apaga con `pies_en_pedales` en `Tripulacion`.
- **Primera persona:** solo se activa para el personaje cuya cámara se está viendo en ese momento. Con la cámara de seguimiento o la cámara libre (V), los tres se ven con cabeza.

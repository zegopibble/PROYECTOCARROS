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
| `scripts/personajes/dedos_mano.gd` | los 10 dedos (2 falanges cada uno): gestos para emotes y para agarrar |
| `scripts/personajes/cola_rebote.gd` | `SkeletonModifier3D`: acomoda la cola en el asiento y la hace rebotar |
| `materiales/pelaje.gdshader` | sombreado cel con vetas de pelo y borde de luz |
| `pruebas/prueba_personaje.tscn` | prueba automática con capturas en `pruebas/capturas/` |
| `pruebas/prueba_expresiones.tscn` | prueba de expresiones, parpadeo y manos en el volante |
| `pruebas/prueba_voz.tscn` | prueba de la tripulación en la camioneta y de la boca que habla |

## Diseño (boceto del muñeco de nieve)

- **Cuerpo:** dos esferas suaves, una cabeza redonda grande arriba y un torso redondo más gordito abajo, sin cuello, con un pliegue entre las dos.
- **Cara minimalista:**
  - ojitos negros ovalados verticales (con un aro claro y un brillo para que se vean sobre el antifaz);
  - una boca de línea recta;
  - cejas que solo aparecen con las expresiones.
- **Manos y botitas flotantes:** las manos son guantes con 5 dedos y las botitas son gorditas, con borde arriba. No tienen brazos ni piernas, así que no atraviesan puertas ni asientos.
- **Mapache:**
  - pelaje gris suave, pancita crema y hocico claro con nariz negra;
  - antifaz negro redondeado;
  - orejitas triangulares;
  - cola esponjosa con anillos.
- **Construcción:** el modelo se arma con `blender/tierno_build.py`, dentro de Blender, escena "Personaje". El diseño anterior quedó respaldado en `blender/personaje_base_v1.blend`.

## Medidas (pensadas para la camioneta)

- **Estatura:** de pie mide ~0.84 m con orejas; el cuerpo mide 0.38 m de ancho.
- **Origen:** está en el piso bajo el asiento. Sentado, la base del torso queda a 32 cm, la altura del cojín.
- **Posición en la camioneta** (coordenadas de Godot, relativas a la camioneta):

  | Asiento | Posición |
  |---|---|
  | Conductor | `(0.5, 0.70, -0.20)` |
  | Pedales | `(0, 0.59, -0.05)` (casi en línea con los otros) |
  | Mapa | `(-0.5, 0.70, -0.20)` |

- **Manos y botas:**
  - Las manos del conductor flotan sobre el aro del volante.
  - Las botitas del de pedales van sobre los pedales.
  - Los demás tienen las manos en el regazo y las botitas colgando delante del asiento.

## Mallas (todas en el mismo esqueleto)

`Cabeza` (con antifaz, hocico y nariz), `Torso` (con pancita), `Ojos`, `Cejas`, `Boca`, `Mano_Izq`, `Mano_Der`, `Pie_Izq`, `Pie_Der`, `Orejas_Mapache`, `Orejas_Mono`, `Cola_Mapache`, `Rol_VendaOjos`, `Rol_Audifonos`, `Rol_CintaBoca`.

**Ranuras de material:** el nombre del material en Blender es la "ranura" que usa `SkinData`.
- Pelaje y piel: `Skin_Primario`, `Skin_Secundario` (pancita), `Skin_Hocico`, `Skin_Antifaz`, `Skin_Nariz`, `Skin_Patas` (manos y botas), `Skin_Oreja_Interior`, `Skin_Cola_A`, `Skin_Cola_B`.
- Ojos y boca: `Ojo_Pupila`, `Ojo_Blanco`, `Boca_Interior`, `Lengua`.
- Accesorios de rol: `Rol_*`.

## Esqueleto y sockets

- **Huesos:**
  - `Raiz`, `Tronco` (torso), `Craneo` (cabeza);
  - `Mano_L`, `Mano_R`, `Pie_L`, `Pie_R`, independientes;
  - dedos: `Dedo_<Pulgar|Indice|Medio|Anular|Menique>_<1|2>_<L|R>` (2 falanges por dedo, 20 huesos);
  - `Cola_1` y `Cola_2`.

  Los nombres de los huesos no repiten los de las mallas, porque Godot les cambiaría el nombre.
- **Sockets:** son `BoneAttachment3D`.

  | Socket | Hueso |
  |---|---|
  | `Socket_Sombrero` | `Craneo` (arriba) |
  | `Socket_Orejas` | `Craneo` (para orejas intercambiables) |
  | `Socket_Cara` | `Craneo` (frente a los ojos) |
  | `Socket_Torso` | `Tronco` |
  | `Socket_Cola` | `Tronco` (atrás, abajo) |

## Animaciones

Solo hay dos, a propósito: cada personaje lo controla un jugador, no son NPCs.

| Animación | Uso |
|---|---|
| `Idle_Sentado` | solo respira (un rebote muy leve); es la de los tres roles |
| `Panico` | al chocar: manos arriba, temblando y boca en "O" |

Lo demás lo hace el juego según lo que hace cada jugador:
- las manos del conductor van al volante real (`manos_volante.gd`);
- las botitas del de pedales van a los pedales (`pies_pedales.gd`);
- la boca se mueve con la voz.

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
- **Cejas** (escondidas dentro de la cabeza hasta que una expresión las saca): `Cejas_Enojadas`, `Cejas_Tristes`, `Cejas_Arriba`.
- **Boca** (la base es la línea recta del boceto): `Boca_Sonrisa`, `Boca_Triste`, `Boca_O` (pánico), además de `Boca_Abierta` y `Boca_Ancha`, que usa la voz.

Expresiones disponibles: `neutral` (la cara del boceto), `feliz`, `contento` (ojos ^ ^), `concentrado`, `enojado`, `triste`, `sorprendido`, `asustado` (boca en "O") y `aburrido`.

```gdscript
p.set_expresion("enojado", 2.0)   # 2 s y luego vuelve el humor automático
p.set_expresion("triste", 0)      # fija hasta llamar soltar_expresion()
p.soltar_expresion()
p.parpadear_ahora()
```

- **Humor automático:** viene apagado (`humor_automatico = false`), porque son jugadores y no NPCs. La cara cambia por eventos (chocar, hablar) o con `set_expresion()`, por ejemplo desde un botón de emotes.
- **Parpadeo:** rápido (0.12 s), cada 1.8–5 s, a veces doble (`parpadear`, `segundos_entre_parpadeos`).
- **Pánico:** al chocar ponen cara de asustados.
- **Voz:** al hablar, la boca se abre encima de la expresión que tengan.

## Manos en el volante

`manos_volante.gd` es un `SkeletonModifier3D` que `Tripulacion` le agrega al conductor (`manos_en_volante`). Cada frame pone las manos flotantes a las 9 y a las 3 del aro del volante, ya girado:
- la palma queda del lado del conductor y los dedos rodean el borde del aro (gesto `agarrar`);
- como no tienen brazos, siguen el volante en todo su giro (`giro_max_manos`).

Ajustes: `radio` (0 = se toma de la malla), `separacion` (hacia el conductor) y `adentro` (qué tan adentro del aro queda la palma).

El volante gira contra las manecillas al ir a la izquierda (A), visto desde el conductor. Le quité las cintas grises al aro.

## Pies en los pedales y primera persona

- **Pies en los pedales:** el de pedales va sentado en la banca de en medio con las botitas flotando sobre los pedales (`pies_pedales.gd`): la izquierda en el freno y la derecha en el acelerador. Bajan cuando se pisa cada pedal. Se apaga con `pies_en_pedales` en `Tripulacion`.
- **Primera persona:** solo se activa para el personaje cuya cámara se está viendo en ese momento. Con la cámara de seguimiento o la cámara libre (V), los tres se ven con cabeza.

## Dedos y gestos (para emotes)

Cada mano tiene 5 dedos con 2 falanges. `dedos_mano.gd` (lo agrega el controlador) los mueve con transiciones suaves.

```gdscript
p.set_gesto_mano("R", "paz")             # "L", "R" o "ambas"
p.set_gesto_mano("ambas", "pulgar_arriba")
p.set_dedos("L", [0.0, 0.0, 1.0, 1.0, 1.0])   # control fino: cierre de pulgar…meñique (0 abierto, 1 cerrado)
```

- **Gestos:** `abierta`, `relajada` (la normal), `puno`, `agarrar`, `senalar`, `pulgar_arriba`, `paz`, `rock`, `ok` y `saludo`.
- **Automáticos:** el conductor usa `agarrar` sobre el volante y en el pánico las manos se abren.
- **Ajustes:** `doblez_1` / `doblez_2` (grados por falange), `factor_pulgar` y `velocidad`.

## Primera persona de los 3 y mirar con el mouse

| Tecla | Acción |
|---|---|
| **1 / 2 / 3** | ver por los ojos del conductor / pedales / mapa; ese pasa a ser tu jugador local (su micrófono y la tecla T son los tuyos) |
| **C** | sigue recorriendo las cámaras como antes |
| **Mouse** | mueve la cabeza; el mouse queda capturado al entrar a una cámara de cabina |
| **Esc** | suelta el mouse; un clic lo vuelve a tomar |

- **Límites:** 110° a cada lado, 50° arriba y 60° abajo (`mirar_lados`, `mirar_arriba`, `mirar_abajo` y `sensibilidad` en `Tripulacion`).
- **La cabeza también gira:** `mirada_cabeza.gd` (lo agrega el controlador) voltea el hueso `Craneo` hasta 75° hacia donde mira el jugador, así los demás ven a dónde voltea.
- **En red:** cada jugador manda su `yaw` y `pitch` y los demás llaman `personaje.set_mirada(yaw, pitch)`.
- **Prueba:** `pruebas/prueba_mirada.tscn`.

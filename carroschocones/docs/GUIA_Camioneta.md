# ¡Tres Monos al Volante! — Camioneta destruible

Cómo está hecha la camioneta en Blender, cómo se integra en el proyecto `carroschocones` y cómo funciona.

| Archivo (en `carroschocones`) | Qué es |
|---|---|
| `blender/camioneta.blend` | archivo fuente de Blender (la carpeta tiene `.gdignore`, Godot no lo importa) |
| `modelos/camioneta.glb` | el modelo exportado que usa Godot |
| `escenas/camioneta.tscn` | la camioneta lista para usar: `VehicleBody3D` con `carro.gd`, el modelo, `DanosCamioneta` y la cámara de seguimiento |
| `scripts/danos_camioneta.gd` | componente: ruedas y colisiones desde el modelo, desgaste por tiempo, piezas que se desprenden, cabina animada, cámaras |
| `scripts/camara_libre.gd` | cámara libre para revisar el coche (tecla V), hija de la camioneta |
| `scripts/carro.gd` | tu script de manejo (W acelerar, S frenar / reversa, RPM simuladas, vida). Solo se hicieron opcionales `Cabina`, `MarcaFrente` y `Humo` |
| `materiales/contorno.gdshader` | contorno negro de caricatura |
| `pruebas/prueba_camioneta.tscn` | prueba automática: maneja sola contra el muro, toma capturas y escribe `pruebas/capturas/reporte.txt` |

---

## 1. Jerarquía de mallas y pivotes en Blender

El modelo está en la escena **Camioneta**, dentro de la colección **Camioneta_TresMonos**.
Convención: el frente mira hacia **−Y** en Blender (en Godot queda en **+Z**) y el conductor va del lado **+X**.

```
Camioneta                (Empty raíz, en el suelo, centrado)
├─ Chasis                (bastidor)
│  ├─ Carroceria         (todo lo fijo de afuera, unido en 1 malla, subdividida cada ~30 cm para poder abollarse)
│  └─ Motor              (V8: bloque, tapas rojas, filtro cromado, radiador, ventilador, batería; tiembla con el desgaste)
├─ Interior
│  ├─ Interior_Fijo      (asientos, columna, lona rota… unido)
│  ├─ Asiento_Conductor_Roto  (desgarre del cojín con 2 resortes asomando)
│  ├─ Tablero            tiembla
│  │  ├─ Velocimetro, Velocimetro_Aguja
│  │  ├─ Manometro_Freno, Manometro_Aguja
│  │  └─ Brujula → Brujula_Aguja
│  ├─ Volante            gira (eje Z local) · hijo: Volante_Rayos_Cinta
│  ├─ Pedal_Acelerador / Pedal_Freno   bisagra en X
│  ├─ Pedal_*_Resorte    se comprime (escala)
│  ├─ Retrovisor_Interior, Guantera_Puerta, Cable_Tablero_1..3, Cable_Techo_1..2
│  ├─ Portapapeles → Mapa → Mapa_Ruta, Marcador
│  ├─ Bocina_Aire, Bocina_Pera, Palanca_Senas
├─ Piezas_Destructibles
│  ├─ DET_Rueda_DI / DD / TI / TD
│  ├─ DET_Faro_I / D     (hijo: Faro_Luz_* = SpotLight)
│  ├─ DET_Retrovisor_I / D
│  ├─ DET_Parachoques_Del
│  ├─ DET_Parabrisas     (hijos ocultos: Parabrisas_Grietas_1 / _2)
│  ├─ DET_Ventana_I      ventana del conductor (grietas ocultas: Ventana_I_Grietas_1 / _2)
│  ├─ DET_Ventana_D      ventana del copiloto, casi toda bajada para sacar la palanca de señas
│  ├─ DET_Ventana_Trasera
│  ├─ DET_Capo
│  └─ DET_PuertaTrasera
├─ Camaras               CAM_Conductor, CAM_Pedales, CAM_Mapa
├─ FX                    FX_Escape, FX_Radiador, FX_Motor, FX_Tornillos,
│                        FX_Polvo_Parabrisas, FX_Chispas_DI/DD/TI/TD/Parachoques
├─ COL_Chasis            colisión (caja, solo alambre)
└─ COL_Cabina            colisión (caja, solo alambre)
```

**Reglas que el script de Godot da por hechas:**

- **Prefijo `DET_`** marca a las piezas que se pueden desprender. Las letras **D/T** indican delantera o trasera e **I/D**, izquierda o derecha.
- **El origen de cada pieza está en su punto de unión**, por eso la física se ve creíble:
  - ruedas: en el centro del buje;
  - capó: en la bisagra trasera, para que se abra hacia arriba;
  - puerta trasera: en la bisagra de abajo;
  - retrovisores y faros: donde se atornillan;
  - pedales: en la bisagra del piso;
  - volante: en el centro, con el eje de giro en su Z local.
- **Ningún objeto tiene escala** (está aplicada a la malla). Así las `CollisionShape3D` no salen deformadas.
- **Las Custom Properties de cada `DET_`** (`pieza_tipo`, `masa_kg`, `umbral_ms`, `fragilidad`, `umbral_romper_ms`) viajan como *extras* del glTF y el script las lee. Puedes ajustar la resistencia de cada pieza desde Blender (Propiedades del objeto → Custom Properties) sin tocar código. Si tu versión de Godot no importara los extras, el script deduce el tipo por el nombre y usa los valores de `DEFECTOS`.
- Los `COL_*` son cajas simples. El script los convierte en formas convexas y los oculta.

Si quieres editar la carrocería: las piezas sueltas originales se unieron en `Carroceria` e `Interior_Fijo`. Para cambiar algo, entra en modo Edición o separa por material (`P` → Por material).

## 2. Exportar a Godot

En Blender: **Archivo → Exportar → glTF 2.0 (.glb)**.

- **Incluir:** Limitar a *colección activa* `Camioneta_TresMonos` (o selecciona `Camioneta` con sus hijos). Activa ✅ *Propiedades personalizadas*, ✅ *Cámaras* y ✅ *Luces puntuales*.
- **Transformar:** ✅ *+Y arriba*.
- **Malla:** ✅ *Aplicar modificadores*.
- Guárdalo en tu proyecto, por ejemplo `res://modelos/camioneta.glb`.

> Las grietas del parabrisas están ocultas en Blender. Si las exportas con *Solo visibles* activado no se incluyen, así que deja esa opción apagada.

En Godot ya está todo armado: `pista_prueba.tscn` usa `escenas/camioneta.tscn` en lugar del coche de pruebas (que sigue en `escenas/carro.tscn`).
Cuando vuelvas a exportar el `.glb` desde Blender, Godot lo reimporta en cuanto regresas a la ventana del editor.

**Cómo está dividido el trabajo:**
- `carro.gd` (en el `VehicleBody3D`) maneja: volante, pedales (solo W y S, sin clutch ni cambios), vida, choque contra el techo y reinicio con R. S frena mientras avanzas; ya detenido (menos de 3 km/h) sigue apretado y echa reversa. W frena primero si ibas de reversa. Ajustes: `velocidad_max_kmh`, `velocidad_reversa_kmh`, `multiplicador_fuerza`, `velocidad_para_reversa_kmh`.
- `DanosCamioneta` (nodo hijo) lee esas entradas y añade todo lo de la camioneta. Su vida es la misma `vida_actual` de `carro.gd`, así que el HUD de pruebas la muestra. Al reiniciar con R se vuelven a montar todas las piezas.

| Acción | Tecla | Rol |
|---|---|---|
| volante | A / D o flechas | Conductor |
| acelerar / frenar (y reversa ya detenido) | W / S o flechas | Pedales |
| bocina / paleta de señal | H / G | Mapa (acciones `mapa_bocina`, `mapa_senal`) |
| primera persona conductor / pedales / mapa | 1 / 2 / 3 | pruebas |
| quitar / poner la pantalla negra del conductor | B | pruebas (debug) |
| ocultar / mostrar la ayuda de controles | Tab | HUD |
| cambiar cámara (seguimiento → conductor → pedales → mapa) | C | pruebas |
| cámara libre: el mouse gira alrededor del coche, la rueda acerca y aleja, clic derecho + arrastrar mueve el punto de mira, clic central lo recentra, Esc sale | V | pruebas |
| reiniciar | R | pruebas |

Las acciones de la bocina, la palanca y la cámara se crean solas al arrancar si no están en el Mapa de entrada.

## 3. Interior en primera persona

| Puesto | Cámara | Qué ve | Qué se anima |
|---|---|---|---|
| **Conductor** (izq., ciego) | `CAM_Conductor` (FOV 80°) | volante enorme con cinta, asiento con resortes rotos, velocímetro roto, cables, retrovisor interior | el volante gira ~1.3 vueltas al tope; la aguja del velocímetro salta y se atora |
| **Pedales** (centro, sordo) | `CAM_Pedales` (mira 38° hacia abajo, FOV 85°) | pedales gigantes oxidados con resortes, manómetro, el camino por encima del tablero | los pedales giran en su bisagra (28°); los resortes se comprimen; la aguja del manómetro sigue al freno |
| **Mapa** (der., mudo) | `CAM_Mapa` (FOV 80°) | portapapeles con mapa arrugado y marcador, brújula, bocina de aire, palanca de señas | la brújula oscila con resorte amortiguado; la pera de la bocina se aplasta; la palanca sale por la ventana (−85°) |

Además, todos los puestos ven la guantera rota, la lona del techo colgando, los cables expuestos y los retrovisores laterales por las ventanas.

**Limitaciones de cada rol:**

- **Conductor a oscuras:** `Tripulacion.conductor_a_oscuras` (activado por defecto) pone una capa negra cuando miras por los ojos del conductor; el HUD sigue encima. B la quita/pone mientras pruebas. Las pruebas automáticas la apagan.
- **Cámara de pedales:** va a una altura fija (`altura_camara_pedales` = 1.62) porque ese personaje se sienta más bajo; ve el parabrisas por encima del tablero y, mirando hacia abajo con el mouse, sus botas sobre los pedales.
- **Paleta de señal (G):** ya no está clavada en la cabina. Está oculta y solo sale por la ventana del navegante `segundos_senal` (1.6 s), girando para quedar de frente; el HUD muestra "¡SEÑAL!" mientras está afuera.
- **Bocina de aire:** chica, colgada del marco superior del parabrisas mirando hacia adelante; la pera roja cuelga junto a ella (el código la sigue aplastando con H).
- *Sordo* y *mudo* dependen de tu sistema de audio y voz. Por ejemplo, el jugador de pedales puede tener su propio bus de audio silenciado.
- Para jugar en pantalla dividida, cada jugador necesita su propio `SubViewport` con la cámara de su rol. Por ahora la tecla C solo sirve para revisar las cámaras.

## 4. Desgaste por el paso del tiempo

Cada cuadro de física se resta vida (con `recibir_dano()` de `carro.gd`):

```gdscript
tasa = desgaste_base + desgaste_por_velocidad * velocidad + desgaste_por_acelerar * acelerador
vida_actual -= tasa * delta
```

Con los valores por defecto, la camioneta dura unos **3 minutos** a fondo (15–20 m/s) sin chocar. Los choques restan aparte (`desgaste_por_impacto`).

| Fase | Salud | Efectos |
|---|---|---|
| **1** | > 66 % | humo blanco leve en el escape, vibración sutil |
| **2** | 33–66 % | humo gris, el motor tose (corta la potencia 0.35 s y suelta una bocanada), tornillos que saltan del tablero cada 3–7 s, el volante, el tablero y el capó tiemblan fuerte |
| **3** | < 33 % | humo negro, el radiador echa vapor hacia el parabrisas, el retrovisor interior se afloja y bailotea, tos y tornillos cada 1–2 s, traqueteo extremo |
| **0** | 0 | `carro.gd` marca el coche como destruido |

El temblor (`intensidad_temblor`) crece con el daño al cuadrado y con la velocidad. Mueve el tablero, el volante, el retrovisor, la guantera, el portapapeles, el capó y las 3 cámaras.

## 5. Choques y desprendimiento

1. **Detección:** compara la velocidad del cuadro anterior con la actual mientras la carrocería toca algo, y toma del motor de física (Jolt) el punto de contacto con más impulso. La fuerza se mide como **cambio de velocidad en m/s**, así que no depende de la masa del vehículo. Los toques suaves con el suelo se ignoran.
2. **Elegir las piezas:** se toman las piezas `DET_` del lado del golpe más cercanas al contacto (distancia ÷ `fragilidad`). Un golpe suave afecta a 1 pieza; uno fuerte, hasta 4.
3. **Soltarla:** la pieza se re-parenta a un `RigidBody3D` nuevo en la escena, se le crean formas convexas y recibe la velocidad del vehículo más un `apply_impulse` hacia afuera y hacia arriba, con giro aleatorio. Durante 0.6 s no choca con la camioneta, para que no salga disparada desde adentro.

| Pieza | Umbral | Comportamiento |
|---|---|---|
| Retrovisor | 2 m/s | sale despedido al rozar un muro |
| Faro | 3 m/s | primero queda colgando de un `PinJoint3D` (cable) con la luz parpadeando; con el siguiente golpe, o si el primero es el doble de fuerte, sale volando y la luz se apaga |
| Parachoques | 3.5 m/s | se suelta de un lado (queda colgado del extremo opuesto al golpe) y arrastra chispas; con otro golpe sale volando |
| Capó | 4 m/s | se abre 80° tapando la vista y aletea; con otro golpe sale volando |
| Puerta trasera | 4 m/s | se desprende rebotando |
| Rueda | 6 m/s, golpe lateral | sale rebotando. Se borra su `VehicleWheel3D`, así que la esquina cae, arrastra metal con chispas y la camioneta jala hacia ese lado |
| Parabrisas | 2.5 / 7 m/s (golpes frontales) | primero aparecen grietas (2 niveles); con un golpe fuerte estalla en fragmentos de vidrio triangulares, queda el marco vacío y entra polvo con el viento |
| Ventanas (puertas y trasera) | 2 / 5.5 m/s | se agrietan y luego estallan en fragmentos que caen con física (detección continua de colisiones, para que no atraviesen muros). Duran `vida_fragmentos` segundos |

Los umbrales salen de las Custom Properties de Blender. Si no llegan, se usan los valores de `DEFECTOS` en `danos_camioneta.gd`. Desde otros scripts (explosiones, obstáculos) también puedes llamar `recibir_impacto(punto_global, fuerza)`.

**Señales de `DanosCamioneta` para sonido y UI:** `fase_desgaste_cambiada`, `motor_tosio`, `tornillo_salto`, `pieza_desprendida(tipo, nombre)`, `pieza_danada(tipo, nombre, estado)`, `parabrisas_agrietado(nivel)`, `parabrisas_roto`, `bocina_tocada`, `senal_cambiada(alzada)`, `camara_cambiada(nombre)`. Las de vida y destrucción siguen siendo las de `carro.gd`.

## 6. Deformación por choques (estilo GTA)

`DanosCamioneta` abolla de verdad las mallas de `mallas_deformables` (por defecto `Carroceria`, `DET_Capo`, `DET_Parachoques_Del` y `DET_PuertaTrasera`):

- **La fuerza se acumula durante todo el choque.** Un choque dura varios cuadros de física; se suma su fuerza en una ventana de 0.25 s y la abolladura se hace más honda mientras dura.
- **Cómo se hunde:** los vértices dentro del radio del golpe se empujan hacia dentro del coche con caída suave, más un ruido fijo que los arruga. El ruido es igual para los vértices que comparten posición, así que la malla no se rompe.
- **Límite:** ningún vértice se mueve más de `deformacion_max_total` (45 cm) aunque el coche choque muchas veces.
- **Normales:** se recalculan después de cada abolladura, para que la luz marque los dobleces.
- **Reparación:** al presionar R todo vuelve a la forma original.

Ajustes en el Inspector (grupo *Deformación*):

| Ajuste | Qué hace |
|---|---|
| `abolladura_por_ms` | hundimiento por cada m/s de golpe |
| `abolladura_max` | hundimiento máximo de un solo choque |
| `radio_base`, `radio_por_ms` | tamaño de la zona abollada |
| `arrugado` | 0 = abolladura lisa, 1 = muy arrugada |
| `altura_abolladura` | el contacto suele caer en la orilla baja de la colisión; la abolladura se centra a esta altura |

También puedes llamar `abollar(punto_global, direccion, fuerza, profundidad)` desde otros scripts, por ejemplo para una explosión, y conectar la señal `abollado` para poner el sonido de metal.

> **Para que una pieza se pueda abollar necesita vértices.** Si agregas piezas nuevas en Blender, subdivide sus caras grandes y agrega su nombre a `mallas_deformables`.

## 7. Estilo visual

- **Vidrio:** todo lo que en Blender usa `TM_Vidrio` se dibuja en Godot con `materiales/vidrio.gdshader`: tinte azulado, casi transparente de frente y más reflejante en los bordes (Fresnel), con brillo especular y dos rayas de reflejo de caricatura que corren por el vidrio cuando el coche se mueve. Los fragmentos usan el mismo shader, más opaco para que se vean. Los retrovisores exteriores llevan un material de espejo.

- **Faros:** el brillo se controla desde `DanosCamioneta` → *Faros* en el Inspector (`energia_faros`, `alcance_faros`, `angulo_faros`, `brillo_lentes`). Esos valores se aplican al arrancar, sin importar lo que traiga el `.glb`. Si los subes, recuerda que el *glow* de la pista los hace ver todavía más brillantes.

- **Pintura horneada:** `Carroceria`, `DET_Capo` y `DET_PuertaTrasera` usan una pintura procedural (Noise + ColorRamp + Bevel + AO) con óxido orgánico, bordes despintados, suciedad abajo y parches de retoque. Se hornea a PNG de color y rugosidad con `blender/arte_exterior.py` (`blender/texturas/*_Color.png`, `*_Rugosidad.png`) y viaja empacada dentro del `.glb` (materiales `TM_Carroceria_Pintura`, `TM_Capo_Pintura`, `TM_PuertaTrasera_Pintura`). Para cambiar el óxido: ajusta los nodos en `material_pintura()` y vuelve a hornear.
- **Volumen:** la carrocería, cofre, caja, defensa, tablero y asientos tienen modificador *Bevel* + *Smooth by Angle*; se aplican al exportar (`export_apply=True`).
- **Detalles (`blender/camioneta_detalles.py`):** todo lo nuevo son objetos `ART_*` hijos de nodos existentes; no se renombró, movió ni re-pivoteó nada (se verificó que los 86 nodos originales conservan nombre y transform).
  - Exterior: `ART_Rueda_XX_Detalle` (dibujo de la llanta + birlos, gira y vuela con la rueda), `ART_Faro_X_Detalle` (reflector, foco, lente abombado `TM_Vidrio_Faro`, bisel), `ART_Rejilla` (rejilla tipo panal con fondo negro), `ART_Manijas_Exterior`, `ART_Empaques_Goma` (ventanas, parabrisas y ventana trasera).
  - Interior: `ART_Tablero_Detalle` (visera curva, radio con perillas y botones, interruptores, ahogador, forro de la columna, palanca de direccionales, cables), carátulas con números (`TM_Dial_*`), `ART_Volante_Detalle` (claxon y cinta aislante; gira con el volante), `ART_Pedal_*_Varilla`, `ART_Pedales_Piso` (tapete de hule y fuelles), freno con textura antiderrapante, mapa dibujado en `TM_Papel_Mapa`, `ART_Cabina_Detalle` (techo con tapiz, luz de techo, agarradera del navegante, puertas por dentro con descansabrazos, manija, manivela y seguro) y `ART_Asientos_Costuras` (costuras, pespuntes y un resorte salido). Las texturas dibujadas están en `blender/texturas/`.
  - Reglas: no nombres nada nuevo `DET_*`, `Cable_*` ni `*Grietas*` (el código busca esos patrones), y los hijos de los pedales no deben pasar de la parte de arriba del pedal (`pies_pedales.gd` usa esa altura para apoyar la suela).
- Con `estilo_toon = true`, `DanosCamioneta` cambia los materiales importados a sombreado *toon*, filtro anisotrópico para las texturas horneadas, brillo de orilla (`rim_toon`) y contorno negro (`contorno.gdshader`), excepto al vidrio y a las luces. Las piezas oscuras sin textura pierden el reflejo metálico para no verse azules.
- **Humo:** las partículas usan una textura circular suave (`GradientTexture2D` radial) con rotación, turbulencia y curva de escala (nacen chicas, se inflan y siguen creciendo): bolitas de caricatura en vez de cuadros. Las chispas usan una versión pequeña y brillante.
- La pista (`pista_prueba.tscn`) tiene SSAO, un poco más de contraste y saturación.
- **Segunda ronda (`blender/camioneta_ajustes2.py`):** asientos acojinados (cojines y respaldos subdivididos e inflados, cuero rojizo gastado, pespuntes y botones de capitoné), cinta negra del volante pegada al aro, espejo retrovisor `TM_Espejo_Interior` azul claro brillante, portapapeles y brújula apoyados sobre el tablero (con patitas `ART_Portapapeles_Soporte`), bocina movida y más chica, salpicadera delantera sin la repisa cuadrada y `ART_Soportes_Estribo` uniendo los estribos al chasis. Respaldo previo: `blender/camioneta_respaldo_antes_ajustes2.blend`.
- **Ruedas y salpicaderas:** `radio_rueda` = 0.49 (la llanta real con dibujo). `bajar_ruedas` = 0.12 cuelga las ruedas más abajo respecto a la carrocería, así en reposo la camioneta queda a la altura del modelo de Blender con cada llanta centrada en su salpicadera. Los arcos de las 4 salpicaderas se agrandaron (radio interno 0.53 → 0.57, ~8 cm de holgura) y las loderas traseras se movieron 8 cm hacia atrás. `_asentar_llantas()` apoya cada llanta en el punto de contacto con el piso, pero nunca la deja subir más de `subida_max_llanta` (0.05 m) sobre su lugar del modelo, para que al rebotar no atraviese la salpicadera. En golpes muy fuertes (caer de más de 1 m) la llanta puede verse metida en el piso un instante mientras la suspensión está a tope.
- **Manijas:** cada puerta tiene solo la manija de arriba, junto a la ventana (se borró `ART_Manijas_Exterior`). Respaldo previo: `blender/camioneta_respaldo_antes_ajustes3.blend`. Prueba: `pruebas/prueba_ruedas.tscn` (caídas, frenón y reporte `reporte_ruedas.txt`).

## 8. Prueba automática

`pruebas/prueba_ajustes.tscn` revisa lo de la segunda ronda: altura de las llantas, estribos, las tres cámaras de cabina (pedales mirando al frente y hacia abajo, conductor a oscuras y en modo debug, mapa y bocina), la paleta de señal, manejo W/S con reversa y el HUD con y sin ayuda (capturas `j*.png` y `reporte_ajustes.txt`).


Abre `pruebas/prueba_camioneta.tscn` y ejecútala con F6. La camioneta:

1. acelera hacia el muro de la pista;
2. toma capturas exteriores y de las 3 cabinas;
3. fuerza la fase 3 del desgaste;
4. reinicia con R y comprueba que todo vuelve a su lugar;
5. la avienta de costado contra el muro lateral.

También toma una captura del motor sin el capó.

Las imágenes y el `reporte.txt`, con cada pieza que se dañó, quedan en `pruebas/capturas/`. Resultado de la última prueba, chocando a 68 km/h de frente: el parabrisas se agrietó dos veces y estalló, el parachoques quedó colgando y salieron volando un faro y un retrovisor. Ninguna rueda se soltó, porque necesitan un golpe lateral. El capó, la parrilla y las salpicaderas quedaron abollados. El reporte incluye cada abolladura: malla, profundidad, vértices movidos y punto del golpe.

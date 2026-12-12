# SWGTR: versión simplificada

El modelo principal sale de `correr_ciudades.m`; los escenarios del Anexo B, de `correr_escenarios.m` y `correr_revoto.m`. El orden completo y qué archivo produce cada tabla del documento están en el `README.md` de la raíz del repositorio. Requiere MATLAB (no corre en Octave, que no tiene `Tiff` ni `writetable`).

## Cómo correrlo

1. Pon la carpeta `swgtr/` dentro de tu carpeta `MATLAB/`, al lado de `GTR-master/`, `datos/` y `resultados/`.
2. Saca `swgtr_matlab/` y `ciudades/` (bórralas o quítalas del path de MATLAB). Tienen funciones con los mismos nombres (`extract_patches`, `cargar_chips`) y podrían mezclarse con las nuevas.
3. Abre `correr_ciudades.m` y dale Run. Procesa las doce ciudades de `P.CIUDADES` (con `P.CIUDADES = {}`, todos los `datos/<ciudad>_s2_2018_2019.tif` que encuentre).
   - Para una prueba rápida: `P.CIUDADES = {'bucaramanga'};  P.MAX_CHIPS = 60;  P.MAPA = false;`
4. Para ver un mapa ya exportado: `ver_mapa('medellin')`.

## Archivos

| Archivo | Qué hace |
|---|---|
| `correr_ciudades.m` | Script principal: parámetros, cada ciudad, tabla de métricas y transferencia |
| `procesar_ciudad.m` | Una ciudad: chips → partición → SWGTR + referencias → métricas → figura → mapa |
| `cargar_chips.m` | Lee el GeoTIFF, normaliza las bandas y corta los chips |
| `gtr_entrenar.m` | Ajusta un GTR con píxeles de uno o varios chips (el SWGTR y el GTR global usan esta misma función) |
| `gtr_clases.m` | Nivel que asigna un GTR a cada píxel de un chip |
| `voto_vecinos.m` | Voto espacial de los `u` vecinos: SWGTR, o la referencia IDW si se le pasa `M = {}` |
| `metricas.m` | OA, AA, Kappa, curva CS, ABC y MAE |
| `extract_patches.m` | Ventanas 9×9 alrededor de cada píxel |
| `exportar_mapas.m` | Mapas `.tif` + `.tfw` + `.prj` para QGIS |
| `ver_mapa.m` | Figura con el mapa observado, el estimado y la incertidumbre |
| `gee_exportar.js` | Earth Engine: Sentinel-2 + nivel de pobreza, un GeoTIFF por ciudad |

## Correr todas las ciudades (nov. 2026)

`correr_ciudades.m` corre las doce ciudades del estudio (o, con `P.CIUDADES = {}`, todos los `datos/<ciudad>_s2_2018_2019.tif`) y guarda cada ciudad apenas termina:

- `metricas_por_ciudad.csv` **acumula**: correr una ciudad reemplaza solo sus filas y conserva las de las demás. Cada fila trae `config` (firma de los parámetros) y `fecha`; solo se mezclan filas con la misma `config`. El CSV de la versión anterior (sin `config`) se guarda como `metricas_por_ciudad_anterior_<fecha>.csv`.
- `modelo_<ciudad>.mat` se guarda antes del mapa completo, con el campo `config`.
- La transferencia usa todos los `modelo_*.mat` con la misma `config`, no solo los de la corrida.
- `estado_corrida.csv`: qué ciudades terminaron y el error de las que no.
- `P.EXCLUIR` salta ciudades (p. ej. `{'barbosa'}` o las variantes `_am`), `P.MIN_CHIPS` fija el mínimo de chips y `P.REHACER = false` salta las ciudades que ya tienen modelo con la misma `config`.
- Si Earth Engine partió un GeoTIFF grande en varios archivos (`<ciudad>_s2_2018_2019-0000...tif`), el script avisa y no los procesa: hay que unirlos primero.

## Escenarios de muestreo: ¿dónde ir a encuestar?

`escenarios_muestreo.m` compara tres maneras de conocer el IPM de una ciudad. La máscara del DANE hace de verdad: es lo que encontraría la encuesta si fuera a medir.

| Escenario | Qué hace |
|---|---|
| Solo SWGTR | El modelo predice toda la ciudad. Sin trabajo de campo |
| Híbrido | El SWGTR predice todo; los chips con incertidumbre mayor que `P.TAU` se encuestan y ahí se usa lo encuestado |
| Solo ECV | Se encuestan `k` chips al azar, sin mirar la imagen, y el resto se completa por IDW desde lo conocido. Recibe el mismo `k` que el híbrido |

Cómo correrlo: abre `escenarios_muestreo.m`, ajusta `P.CIUDAD` y `P.TAU`, y dale Run. Para una prueba rápida: `P.CH = 32; P.MAX_CHIPS = 150; P.REPS = 5;`.

Decisiones de diseño:

- **Partición por bloques** (`particion_bloques.m`): los chips se agrupan en bloques de `P.BLOQUE x P.BLOQUE` y los bloques completos se reparten en `P.K` pliegues. Cada chip se predice con los GTR de los chips de entrenamiento de su pliegue, nunca con su bloque. `P.BUFFER = 1` además saca del entrenamiento el anillo de chips que toca al pliegue de prueba. Así ningún chip evaluado tiene un vecino de entrenamiento pegado.
- **Un GTR por chip, una sola vez**: cada GTR local solo usa los píxeles de su chip, así que no depende del pliegue. Se ajustan todos una vez y cada pliegue usa los suyos.
- **`P.EXIGIR_5 = false`**: exigir los cinco niveles en un chip requiere conocer la verdad, cosa que en campo no se sabe.
- **Incertidumbre del chip**: el promedio de la incertidumbre por píxel en los píxeles con manzana (en campo, la cartografía del DANE dice dónde hay manzanas). Por defecto `P.INCERT = '1-n'`, es decir 1 menos la fracción de votos del nivel ganador. La medida del paper, `sqrt(n(1-n))`, no es monótona: vale 0.5 en n = 0.5 y baja otra vez cuando n < 0.5, así que un píxel con los votos muy repartidos (n = 0.2, muy incierto) queda con 0.4, menos que uno con n = 0.5. Para ordenar chips por prioridad conviene una medida monótona. `P.INCERT = 'paper'` usa la del paper.
- **Igual presupuesto**: para cada fracción de chips encuestados, el híbrido escoge los más inciertos y la ECV los escoge al azar (`P.REPS` repeticiones, se reporta la media y la banda 5-95 %).
- **ECV con la misma información de base** (`P.ECV_CON_CENSO = true`): la ECV interpola desde los chips de entrenamiento del pliegue más los encuestados, igual que el SWGTR parte de los chips de entrenamiento. Con `false`, la ECV interpola solo desde lo encuestado.
- Donde ningún vecino tiene dato, la ECV asigna el nivel más frecuente del entrenamiento del pliegue (en `voto_vecinos` esos píxeles quedaban en el nivel 1 por defecto).

Salidas en `resultados/escenarios/`:

- `<ciudad>_curvas.csv` y `.png`: OA, AA, Kappa y MAE de los tres escenarios según el % de chips encuestados (`tau` es el umbral equivalente del híbrido).
- `<ciudad>_resumen_tau.csv`: los tres escenarios con el umbral `P.TAU`.
- `<ciudad>_lista_campo.csv`: los chips con incertidumbre mayor que `P.TAU`, del más incierto al menos incierto, con latitud y longitud del centro (WGS 84), las esquinas, el nivel predicho, el % de manzanas y un enlace a Google Maps. `nivel_dane_sim` es la verdad del DANE y solo sirve para la simulación.
- `<ciudad>_lista_campo.kml`: los mismos chips como polígonos coloreados por prioridad (rojo, naranja y amarillo por tercios) para Google Earth, Google My Maps o QGIS.

Funciones nuevas: `particion_bloques.m`, `idw_chips.m`, `geo_escena.m`, `utm_a_geo.m` (UTM a latitud y longitud sin Mapping Toolbox; coincide con PROJ hasta 1e-7 grados), `exportar_kml.m` y `escribir_csv.m`. `voto_vecinos.m` ahora devuelve además `nGana` y `sinVoto`; sus dos primeras salidas no cambian.

## Salidas (en `resultados/`)

- `metricas_por_ciudad.csv`: una fila por ciudad y método (`SWGTR`, `IDW`, `GTR_global`, `Mayoritaria`). OA, AA, KI, ABC y MAE se calculan juntando todos los píxeles de prueba; las columnas `_chip` son el promedio por chip.
- `transferencia_AA.csv` y `transferencia_KI.csv`: el GTR global entrenado en la ciudad de la fila y evaluado en los chips de prueba de la ciudad de la columna.
- `modelo_<ciudad>.mat`: modelos, partición y chips de prueba.
- `chip_<ciudad>.png` y `mapas/<ciudad>_pred|verdad|incert|particion.tif`: lo mismo que producía antes `correr_todas_ciudades.m`.

## Qué reemplaza a qué

Antes había dos flujos paralelos (`swgtr_matlab/correr_todas_ciudades.m` y `ciudades/comparar_ciudades.m`) y cinco scripts solo para Barbosa que dependían de variables en memoria.

| Antes | Ahora |
|---|---|
| `correr_todas_ciudades.m` | `correr_ciudades.m` + `procesar_ciudad.m` + `exportar_mapas.m` |
| `comparar_ciudades.m`, `correr_ciudad.m` | `correr_ciudades.m` (referencias y transferencia en la misma corrida) |
| `pipeline_sentinel2.m`, `evaluar_test.m`, `idw_benchmark.m`, `gtr_global.m`, `mapa_estimado.m` | `correr_ciudades.m` |
| `swgtr_fit.m`, `gtr_global_fit.m` | `gtr_entrenar.m` |
| `swgtr_predict_chip.m`, `conf_idw.m`, `conf_global.m` | `voto_vecinos.m` + `gtr_clases.m` |
| `ordinal_metrics.m`, `metricas_globales.m` | `metricas.m` |
| `quantile_normalize.m`, `ciudades/cargar_chips.m` | `cargar_chips.m` |
| `gee_ciudad.js`, `gee_sentinel2_bogota.js` | `gee_exportar.js` |
| `resultados/carga.txt` | `ver_mapa.m` |
| `compute_tensor_index_noipt.m`, `demo_swgtr.m` | eliminados: nada usaba el primero y el segundo era una escena sintética de prueba |

## Qué se mantiene y qué cambia

- **El SWGTR da los mismos números y mapas** que `correr_todas_ciudades.m`: misma partición, mismo muestreo de píxeles y mismo voto. Se comprobó en Octave corriendo las dos versiones sobre recortes reales de Barranquilla, Bucaramanga y Medellín: métricas, modelos, partición y los cuatro mapas salieron idénticos, y las referencias y la transferencia coinciden con las funciones de `ciudades/`.
- `metricas_por_ciudad.csv` ahora tiene la columna `metodo` y cuatro filas por ciudad. Las filas `SWGTR` traen las mismas columnas que antes.
- Las referencias (IDW, GTR global, mayoritaria) solo se habían corrido para Barbosa. `ciudades/` nunca llegó a correr con datos: `datos/resultados_ciudades.mat` y `datos/transferencia.mat` están vacíos.
- La referencia mayoritaria usa el nivel más frecuente del **entrenamiento** (antes se tomaba de la prueba).
- `u = 8` vecinos fijo, como en `correr_todas_ciudades.m` (`ciudades/` usaba el 8 % de los chips de entrenamiento).
- La normalización usa solo los píxeles con imagen, como en `correr_todas_ciudades.m` (`pipeline_sentinel2.m` y `ciudades/` incluían los ceros).

## Para tener en cuenta

- El 16.8 % de validación se separa pero no se usa (igual que antes). Podría servir para escoger `u`, `alpha` o `lambda`.
- `gee_exportar.js`: los rectángulos ahora reproducen exactamente la extensión de tus `.tif` (los de los `.js` anteriores no coincidían), y agregué Cali. Aun así, tus `.tif` traen la imagen y el nivel solo hasta unos 60 m alrededor de las manzanas, y ese recorte no está en ningún `.js`. Además, en el `.tif` de Barranquilla el 15 % de los píxeles con nivel cae en manzanas de Soledad, Puerto Colombia y Sitionuevo según el shapefile del DANE, aunque el script filtra por `08001`. En Medellín, Cali y Bucaramanga casi todo cae en el propio municipio. Si tienes la versión que corriste en Earth Engine, pégala en `gee_exportar.js` para que la metodología quede reproducible y Bogotá salga igual que las demás.

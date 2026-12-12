# SWGTR en MATLAB

Código que estima el nivel del IPM por manzana con imágenes Sentinel-2: un GTR (regresión tensorial
generalizada de rango 1) por *chip* de entrenamiento y voto espacial de los *chips* vecinos (SWGTR).
Las secciones citadas son las del documento del trabajo de grado.

## Requisitos

- **MATLAB** R2021a o posterior, solo el núcleo (no usa toolboxes de pago). No corre en Octave, que no
  tiene `Tiff` ni `writetable`.
- **GTR de Liu et al.** (`trr_train.m`, `trr_test.m`): ya está en `MATLAB/GTR-master/demo_GTR/`.
- **Tensor Toolbox 2.6**: descárgala de <https://www.tensortoolbox.org> (o de
  <https://github.com/andrewssobral/tensor_toolbox>) y déjala en
  `MATLAB/GTR-master/demo_GTR/tensor_toolbox_2.6/`.

Los scripts agregan solos las carpetas al *path*; no hay que configurar nada más.

## Datos de entrada

Una imagen por ciudad en `MATLAB/datos/<ciudad>_s2_2018_2019.tif`, exportada desde Google Earth Engine
con `gee_ciudades_v3.js`:

1. Sube a Earth Engine (Assets → New → Shape files) la capa del DANE *Medida de pobreza multidimensional
   a nivel de manzana* (CNPV 2018) y cambia la ruta de `MANZANAS` al inicio del script.
2. Pega el script en <https://code.earthengine.google.com>, dale Run y, en la pestaña Tasks, RUN en cada
   ciudad. Los archivos quedan en la carpeta `GEE_tesis` de Google Drive.

Cada GeoTIFF trae la mediana sin nubes de junio de 2018 a diciembre de 2019 de las bandas B2, B3, B4 y
B8 (10 m, UTM 18N) y, como última banda, el nivel de IPM (1 a 5; 0 = sin manzana). Para la prueba con
diez bandas (Sección 5.D) se usa `gee_ciudades_v4_10bandas.js`, que deja
`<ciudad>_s2b10_2018_2019.tif`.

## Qué script produce cada resultado

Corre los scripts en este orden. Los que están después de `correr_ciudades.m` reusan los modelos que
este guarda, así que no vuelven a ajustar los GTR (salvo los escenarios del Anexo B).

| Script | Qué hace | Sección | Salida en `MATLAB/resultados/` |
|---|---|---|---|
| `correr_ciudades.m` | Corrida principal: *chips* de 320 m, partición 72.8 / 16.8 / 10.4 %, SWGTR y las referencias (IDW, GTR global y clase mayoritaria), métricas en los *chips* de prueba, mapa de toda la ciudad y transferencia entre ciudades | 5.A a 5.C | `todos_los_chips/` |
| `ensayo_10b_bucaramanga.m` | Corre `correr_ciudades.m` en Bucaramanga con diez bandas y lo compara con cuatro | 5.D | `todos_los_chips_10b/` |
| `comparar_incertidumbre.m` | Compara medidas de incertidumbre según qué tan bien señalan los errores del SWGTR | 4.D | `todos_los_chips/` |
| `mapa_incert_suave.m` | Mapa de la incertidumbre $U(x)$ de toda la ciudad | 5.C | `todos_los_chips/mapas/` |
| `escenario_aplicado.m` | Mapa del escenario Solo ECV frente a ECV + SWGTR con una muestra al azar del 20 % | 5.E | `escenario_aplicado/` |
| `correr_escenarios.m` | Validación por bloques (9×9 *chips*, 5 pliegues, anillo de 3 *chips*): Solo SWGTR, híbrido y Solo ECV | Anexo B | `escenarios_todos/` |
| `correr_revoto.m` | Lo mismo, pero los *chips* encuestados también votan (ECV + SWGTR). Requiere haber corrido `correr_escenarios.m` | Anexo B | `escenarios_todos/` |

Para una prueba rápida, antes de dar Run en `correr_ciudades.m`:
`P.CIUDADES = {'bucaramanga'}; P.MAX_CHIPS = 60; P.MAPA = false;`. `prueba_escenarios.m` hace lo
mismo para los escenarios del Anexo B, en unos minutos.

Para ver una ciudad ya procesada: `ver_mapa('medellin')` (imagen, IPM observado, estimado e
incertidumbre, con zoom sincronizado).

## Parámetros principales

Están al inicio de `correr_ciudades.m` y son los del documento:

| Parámetro | Valor | Significado |
|---|---|---|
| `P.CH` | 32 | lado del *chip* en píxeles (32 × 10 m = 320 m) |
| `P.WIN` | [9 9] | ventana alrededor de cada píxel (90 m) |
| `P.N_CLASE` | 300 | máximo de píxeles por nivel para ajustar cada GTR local |
| `P.U` | 32 | *chips* vecinos que votan |
| `P.ALPHA` | 2 | exponente del peso $1/d^{\alpha}$ |
| `P.LAMBDA` | 1e-3 | penalización ridge del GTR |
| `P.SEMILLA` | 1 | semilla de la partición |

## Salidas de `correr_ciudades.m`

- `metricas_por_ciudad.csv`: una fila por ciudad y método (`SWGTR`, `IDW`, `GTR_global`, `Mayoritaria`)
  con OA, AA, Kappa, ABC y MAE. Las columnas terminadas en `_chip` son el promedio por *chip*.
  Correr una sola ciudad reemplaza sus filas y conserva las demás.
- `transferencia_AA.csv` y `transferencia_KI.csv`: el GTR global de la ciudad de la fila evaluado en las
  demás.
- `modelo_<ciudad>.mat`: GTR ajustados, partición y *chips* de prueba.
- `mapas/<ciudad>_pred|verdad|incert|particion.tif`, con su `.tfw` y `.prj`: se abren directo en QGIS.
- `estado_corrida.csv`: qué ciudades terminaron y el error de las que no.

## Archivos

| Archivo | Qué hace |
|---|---|
| `procesar_ciudad.m` | Una ciudad completa; lo llama `correr_ciudades.m` |
| `cargar_chips.m` | Lee el GeoTIFF, normaliza las bandas y corta los *chips* |
| `extract_patches.m` | Ventana 9×9 alrededor de cada píxel |
| `gtr_entrenar.m` | Ajusta un GTR con `trr_train` (un *chip* para el SWGTR, todos para el GTR global) |
| `gtr_clases.m` | Nivel que asigna cada GTR a cada píxel |
| `voto_vecinos.m` | Voto espacial del SWGTR, o el IDW si no se le pasan modelos |
| `voto_vecinos_suave.m` | El mismo voto, con la incertidumbre $U(x)$ calculada con los puntajes de cada GTR |
| `idw_chips.m` | IDW rápido para los escenarios de muestreo |
| `metricas.m` | OA, AA, Kappa, curva CS, ABC y MAE |
| `particion_bloques.m` | Partición espacial por bloques para la validación del Anexo B |
| `escenarios_ciudad.m`, `revoto_ciudad.m` | Escenarios del Anexo B para una ciudad |
| `escenarios_muestreo.m` | Versión de los escenarios para una sola ciudad, con lista de campo en CSV y KML |
| `diagnostico.m` | Distribución de los niveles por ciudad y distancia entre *chips* de prueba y de entrenamiento (exploratorio) |
| `exportar_mapas.m`, `geo_escena.m`, `utm_a_geo.m` | Georreferencia y exportación de los mapas |
| `exportar_kml.m`, `escribir_csv.m` | Lista de campo en KML y CSV |
| `ver_mapa.m` | Figura de una ciudad |
| `gee_ciudades_v3.js`, `gee_ciudades_v4_10bandas.js` | Exportación de las imágenes en Earth Engine (4 y 10 bandas) |

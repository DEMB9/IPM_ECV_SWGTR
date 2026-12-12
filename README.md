# IPM_ECV_SWGTR

Código en MATLAB y datos de costos del DANE del trabajo de grado *Estimación del nivel de pobreza
multidimensional con imágenes Sentinel-2 y regresión tensorial (SWGTR), y su uso para completar la
Encuesta Nacional de Calidad de Vida (ECV)* — David Esteban Márquez Bayona, Estadística, Universidad
Nacional de Colombia.

## Contenido

```
DANE/
  DANE_plan_accion_2018_000730141.xlsx                    programación presupuestal 2018 del DANE (SPGI),
                                                          entregada como anexo de la respuesta
  DANE_respuesta_peticion_costos_IPM2018_censurada.pdf    respuesta del DANE al derecho de petición sobre
                                                          los costos de la operación del IPM 2018
                                                          (datos personales del peticionario censurados)
MATLAB/
  swgtr/        pipeline del SWGTR: chips, ajuste de los GTR, voto espacial, métricas, mapas y
                escenarios de muestreo (detalle de cada archivo en swgtr/LEEME.md)
  GTR-master/   código de la regresión tensorial generalizada de Liu et al. (TGRS, 2020)
```

Los costos de la ECV 2018 por sede que usa el documento (pago de encuestadores, viáticos, transporte
y supervisión) salen de la hoja `Hoja1` del Excel, filtrando el plan `POBREZA_2018_ENCV`.

## Cómo correr el código

1. Requiere **MATLAB** R2021a o posterior (solo el núcleo). No corre en Octave, que no tiene `Tiff`
   ni `writetable`.
2. Descarga la **Tensor Toolbox 2.6** (<https://www.tensortoolbox.org> o la copia en
   <https://github.com/andrewssobral/tensor_toolbox>) y déjala en `MATLAB/GTR-master/demo_GTR/tensor_toolbox_2.6/`.
3. Exporta las imágenes Sentinel-2 de cada ciudad con `MATLAB/swgtr/gee_ciudades_v3.js` en Google Earth
   Engine (medianas sin nubes de junio 2018 a diciembre 2019, bandas B2, B3, B4 y B8 a 10 m, más una
   banda con el nivel de IPM por manzana del CNPV 2018) y guárdalas en `MATLAB/datos/<ciudad>_s2_2018_2019.tif`.
   Las imágenes no están en el repositorio por su tamaño.
4. Abre `MATLAB/swgtr/correr_ciudades.m` y dale Run. Los escenarios de muestreo del Anexo B salen de
   `correr_escenarios.m` y `correr_revoto.m`.

## Créditos

- Regresión tensorial generalizada (GTR): Liu, J., et al. *Generalized Tensor Regression for
  Hyperspectral Image Classification*. IEEE TGRS, 2020.
- SWGTR: Oviedo, J. y Arrieta-Prieto, M. *Statistical Journal of the IAOS* (publicado en línea).
- Datos de costos: Departamento Administrativo Nacional de Estadística (DANE), Dirección de
  Recolección y Acopio, respuesta al radicado 202620020732.

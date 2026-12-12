// =====================================================================
//  Sentinel-2 + nivel de pobreza (IPM por manzana, DANE - CNPV 2018), un GeoTIFF por ciudad
//  con 11 bandas (B2 B3 B4 B8 B5 B6 B7 B8A B11 B12 + nivel) -> Drive/GEE_tesis -> copiarlo
//  a MATLAB/datos. El nivel va SIEMPRE de última banda (así lo lee cargar_chips.m).
//  Uso: pega en https://code.earthengine.google.com, elige las ciudades en EXPORTAR,
//  dale Run y en la pestaña Tasks dale RUN a cada exportación.
// =====================================================================
var MANZANAS  = ee.FeatureCollection('projects/barbosa-509416/assets/mpm_manzanas');
var CAMPO_IPM = 'ipm';                         // IPM del DANE en porcentaje (0-100)
var INICIO = '2018-06-01', FIN = '2019-12-31'; // compuesto alrededor del censo 2018
var UMBRAL_NUBES = 0.60;                       // Cloud Score+ (valor recomendado)

// Predictores. Las tres primeras deben ser B2 B3 B4 (la figura RGB de MATLAB usa [3 2 1]).
//   10 m: B2 azul, B3 verde, B4 rojo, B8 NIR
//   20 m: B5 B6 B7 borde rojo, B8A NIR estrecho, B11 B12 SWIR (se remuestrean a 10 m al exportar)
// Para volver a la versión de 4 bandas: var BANDAS = ['B2', 'B3', 'B4', 'B8'];
var BANDAS = ['B2', 'B3', 'B4', 'B8', 'B5', 'B6', 'B7', 'B8A', 'B11', 'B12'];

// Rectángulo [oeste, sur, este, norte] (la extensión de los .tif ya exportados) y códigos
// DANE del municipio (null = todas las manzanas del rectángulo, p. ej. la región de Barbosa).
var CIUDADES = {
    barbosa:      {aoi: [-73.85, 5.75, -73.45, 6.15],   cod: null},
    medellin:     {aoi: [-75.67, 6.15, -75.50, 6.35],   cod: ['05001']},
    bucaramanga:  {aoi: [-73.17, 7.05, -73.07, 7.16],   cod: ['68001']},
    barranquilla: {aoi: [-74.90, 10.88, -74.74, 11.06], cod: ['08001']},
    cali:         {aoi: [-76.66, 3.24, -76.40, 3.58],   cod: ['76001']},
    bogota:       {aoi: [-74.25, 4.45, -73.98, 4.84],   cod: ['11001']}
};
var EXPORTAR = ['bogota'];                     // ciudades de esta corrida

var csPlus = ee.ImageCollection('GOOGLE/CLOUD_SCORE_PLUS/V1/S2_HARMONIZED');

EXPORTAR.forEach(function (nombre) {
    var cfg = CIUDADES[nombre];
    var aoi = ee.Geometry.Rectangle(cfg.aoi);

    // 1. Compuesto Sentinel-2 L2A sin nubes (mediana)
    var compuesto = ee.ImageCollection('COPERNICUS/S2_SR_HARMONIZED')
    .filterBounds(aoi).filterDate(INICIO, FIN)
    .linkCollection(csPlus, ['cs_cdf'])
    .map(function (img) { return img.updateMask(img.select('cs_cdf').gte(UMBRAL_NUBES)); })
    .select(BANDAS)
    .median().clip(aoi);

    // 2. Manzanas -> nivel 1: <=10 %, 2: <=20 %, 3: <=33 %, 4: <=56 %, 5: >56 % (0 = sin dato)
    var mz = MANZANAS.filterBounds(aoi).filter(ee.Filter.notNull([CAMPO_IPM]));
    if (cfg.cod) mz = mz.filter(ee.Filter.inList('COD_MPIO', cfg.cod));
    mz = mz.map(function (f) {
        var p = ee.Number(f.get(CAMPO_IPM));
        return f.set('nivel', ee.Algorithms.If(p.lte(10), 1, ee.Algorithms.If(p.lte(20), 2,
                                                                              ee.Algorithms.If(p.lte(33), 3, ee.Algorithms.If(p.lte(56), 4, 5)))));
    });
    print(nombre + ' - manzanas por nivel:', mz.aggregate_histogram('nivel'));  // vacío: revisa cod
    var nivel = ee.Image(0).byte().paint(mz, 'nivel').rename('nivel').clip(aoi);

    // 3. Vista rápida
    Map.addLayer(compuesto, {bands: ['B4', 'B3', 'B2'], min: 0, max: 2500}, nombre + ' RGB');
    Map.addLayer(compuesto, {bands: ['B12', 'B8', 'B4'], min: 0, max: 3500}, nombre + ' SWIR-NIR-rojo', false);
    Map.addLayer(nivel.selfMask(),
                 {min: 1, max: 5, palette: ['1a9641', 'a6d96a', 'ffffbf', 'fdae61', 'd7191c']}, nombre + ' nivel');

    // 4. Exportar (UTM 18N sirve para todas estas ciudades). Orden: BANDAS y, de última, nivel.
    var salida = compuesto.unmask(0).toUint16().addBands(nivel.toUint16());
    print(nombre + ' - bandas exportadas:', salida.bandNames());
    Export.image.toDrive({
        image: salida,
        description: nombre + '_s2_2018_2019',
        folder: 'GEE_tesis', region: aoi, scale: 10, crs: 'EPSG:32618',
        maxPixels: 1e10, fileFormat: 'GeoTIFF'
    });
});
Map.centerObject(ee.Geometry.Rectangle(CIUDADES[EXPORTAR[0]].aoi), 12);
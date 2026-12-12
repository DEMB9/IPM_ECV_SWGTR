// =====================================================================
//  Sentinel-2 + IPM por manzana (DANE, CNPV 2018) — versión 4: 10 bandas
//  12 ciudades: las 10 más pobladas + Popayán y Pereira
//
//  v4: exporta 10 bandas espectrales + el nivel (11 bandas por GeoTIFF):
//      B2 B3 B4 B8 (10 m) + B5 B6 B7 B8A B11 B12 (20 m, remuestreadas bilineal a 10 m)
//      + nivel. Las tres primeras siguen siendo B2 B3 B4 (la figura RGB de MATLAB las usa)
//      y el nivel sigue siendo la ÚLTIMA banda (cargar_chips.m la toma como etiqueta).
//      Archivos: <ciudad>_s2b10_2018_2019.tif en la carpeta de Drive 'GEE_tesis_10b',
//      para no confundirlos con los de 4 bandas. La caja se calcula igual que en v3,
//      así que la grilla de píxeles es la misma que la de los archivos de 4 bandas.
//  Pega en https://code.earthengine.google.com -> Run -> pestaña Tasks -> RUN
//
//  v3.1: se filtra primero por ubicación (radio alrededor de 'centro') para no
//  agotar la memoria de Earth Engine recorriendo todo el asset.
//
//  Cambios respecto a la versión anterior:
//   - 12 ciudades: Bogotá, Medellín, Cali, Barranquilla, Cartagena, Cúcuta,
//     Bucaramanga, Valledupar, Villavicencio, Santa Marta, Popayán y Pereira.
//   - AREA_METRO elige si se exporta solo el municipio núcleo (false) o el
//     núcleo con su área metropolitana / conurbación (true).
//   - La caja de exportación ya NO se escribe a mano: se calcula con los
//     límites de las manzanas seleccionadas, más un margen (MARGEN_M).
//     Así la misma lista sirve con y sin área metropolitana.
//   - Se mantienen: búsqueda del código en 'cod_dane_a' y 'COD_DANE', tolerancia
//     al cero inicial, respaldo con FAO GAUL para manzanas sin código, y no se
//     exporta una ciudad sin manzanas.
// =====================================================================

// ---------- PARÁMETROS QUE DEBES REVISAR ----------
var MANZANAS   = ee.FeatureCollection('projects/barbosa-509416/assets/mpm_manzanas');
var CAMPO_IPM  = 'ipm';          // campo del IPM
var ESCALA_IPM = 100;            // ipm en porcentaje (0-100)
// El asset mezcla dos esquemas de código de manzana; se revisan ambos campos.
var CAMPOS_COD = ['cod_dane_a', 'COD_DANE'];
var SOLO_CABECERA  = true;       // true = solo clase 1 (cabecera)
var MASCARA_URBANA = true;       // true = pone en 0 los píxeles fuera de las manzanas
var DILATACION_M   = 60;         // dilatación de la máscara (para incluir calles)
var MARGEN_M       = 500;        // margen alrededor de las manzanas para la caja
// Radio de búsqueda alrededor del 'centro' (km). Limita la consulta al asset para
// no recorrer las manzanas de todo el país (causa de 'memory capacity exceeded').
var RADIO_NUCLEO_KM = 30;
var RADIO_METRO_KM  = 50;

// false = solo el municipio núcleo (recomendado para comparar con la ECV)
// true  = núcleo + municipios del área metropolitana / conurbación
var AREA_METRO = false;

var INICIO = '2018-06-01';
var FIN    = '2019-12-31';
var UMBRAL_NUBES = 0.60;

// Bandas espectrales a exportar, en este orden (las 3 primeras deben ser B2 B3 B4)
var BANDAS = ['B2', 'B3', 'B4', 'B8', 'B5', 'B6', 'B7', 'B8A', 'B11', 'B12'];
var CARPETA_DRIVE = 'GEE_tesis_10b';
var SUFIJO_ARCHIVO = '_s2b10_2018_2019';

// '' = todas las ciudades; o el nombre de una sola, p. ej. 'cartagena'
var SOLO_CIUDAD = '';

// cod   = código DANE del municipio núcleo
// metro = códigos de los demás municipios del área metropolitana (formal) o de
//         la conurbación (Bogotá y Cali no tienen área metropolitana formal)
// centro = punto dentro del casco urbano (para el respaldo con FAO GAUL)
var CIUDADES = [
  {nombre: 'bogota',        cod: '11001', centro: [-74.08,  4.65],
   // Conurbación (Región Metropolitana Bogotá-Cundinamarca, no es AM formal):
   // Soacha, Mosquera, Funza, Madrid, Chía, Cota
   metro: ['25754', '25473', '25286', '25430', '25175', '25214']},
  {nombre: 'medellin',      cod: '05001', centro: [-75.57,  6.25],
   // AM del Valle de Aburrá: Barbosa, Bello, Caldas, Copacabana, Envigado,
   // Girardota, Itagüí, La Estrella, Sabaneta
   metro: ['05079', '05088', '05129', '05212', '05266', '05308', '05360', '05380', '05631']},
  {nombre: 'cali',          cod: '76001', centro: [-76.53,  3.44],
   // Conurbación (no es AM formal): Yumbo, Jamundí, Palmira, Candelaria
   metro: ['76892', '76364', '76520', '76130']},
  {nombre: 'barranquilla',  cod: '08001', centro: [-74.80, 10.97],
   // AM de Barranquilla: Soledad, Malambo, Puerto Colombia, Galapa
   metro: ['08758', '08433', '08573', '08296']},
  {nombre: 'cartagena',     cod: '13001', centro: [-75.51, 10.40], metro: []},
  {nombre: 'cucuta',        cod: '54001', centro: [-72.50,  7.89],
   // AM de Cúcuta: Villa del Rosario, Los Patios, El Zulia, San Cayetano,
   // Puerto Santander
   metro: ['54874', '54405', '54261', '54673', '54553']},
  {nombre: 'bucaramanga',   cod: '68001', centro: [-73.12,  7.12],
   // AM de Bucaramanga: Floridablanca, Girón, Piedecuesta
   metro: ['68276', '68307', '68547']},
  {nombre: 'valledupar',    cod: '20001', centro: [-73.25, 10.47],
   // AM de Valledupar: Agustín Codazzi, La Paz, Manaure, San Diego
   metro: ['20013', '20621', '20443', '20750']},
  {nombre: 'villavicencio', cod: '50001', centro: [-73.63,  4.14], metro: []},
  {nombre: 'santa_marta',   cod: '47001', centro: [-74.20, 11.24], metro: []},
  {nombre: 'popayan',       cod: '19001', centro: [-76.61,  2.44], metro: []},
  {nombre: 'pereira',       cod: '66001', centro: [-75.69,  4.81],
   // AM Centro Occidente: Dosquebradas, La Virginia
   metro: ['66170', '66400']}
];

var MUNICIPIOS = ee.FeatureCollection('FAO/GAUL/2015/level2')
  .filter(ee.Filter.eq('ADM0_NAME', 'Colombia'));

// ---------- 0. Revisar el asset ----------
print('Primera manzana (verifica CAMPO_IPM y CAMPOS_COD):', MANZANAS.first());
print('Modo: ' + (AREA_METRO ? 'CON área metropolitana' : 'SOLO municipio núcleo'));

// ---------- Funciones ----------
var csPlus = ee.ImageCollection('GOOGLE/CLOUD_SCORE_PLUS/V1/S2_HARMONIZED');

function asignarNivel(f) {
  // Nivel 1: <=10%, 2: 11-20%, 3: 21-33%, 4: 34-56%, 5: >=57%. 0 = sin dato
  var p = ee.Number(f.get(CAMPO_IPM)).multiply(100 / ESCALA_IPM);
  var nivel = ee.Algorithms.If(p.lte(10), 1,
              ee.Algorithms.If(p.lte(20), 2,
              ee.Algorithms.If(p.lte(33), 3,
              ee.Algorithms.If(p.lte(56), 4, 5))));
  return f.set('nivel', nivel);
}

// Filtro por prefijos de código DANE en cualquiera de los campos,
// tolerando la pérdida del cero inicial ('080011' -> '80011').
function filtroCodigos(prefijosBase) {
  var filtros = [];
  prefijosBase.forEach(function (prefijo) {
    var prefijos = [prefijo];
    var sinCero = prefijo.replace(/^0/, '');
    if (sinCero !== prefijo) prefijos.push(sinCero);
    CAMPOS_COD.forEach(function (campo) {
      prefijos.forEach(function (pf) {
        filtros.push(ee.Filter.stringStartsWith(campo, pf));
      });
    });
  });
  return filtros.length === 1 ? filtros[0] : ee.Filter.or.apply(null, filtros);
}

// Manzanas sin código en ninguno de los campos
function filtroSinCodigo() {
  var conAlguno = CAMPOS_COD.map(function (campo) { return ee.Filter.notNull([campo]); });
  return ee.Filter.or.apply(null, conAlguno).not();
}

function procesar(c, i) {
  var municipios = AREA_METRO ? [c.cod].concat(c.metro) : [c.cod];
  var prefijos = municipios.map(function (m) { return SOLO_CABECERA ? m + '1' : m; });

  // Zona de búsqueda: cuadrado alrededor del centro. Se filtra primero por
  // ubicación (usa el índice espacial) y solo después por código.
  var radio = (AREA_METRO ? RADIO_METRO_KM : RADIO_NUCLEO_KM) * 1000;
  var zona  = ee.Geometry.Point(c.centro).buffer(radio).bounds();
  var enZona = MANZANAS.filterBounds(zona).filter(ee.Filter.notNull([CAMPO_IPM]));

  // (a) Manzanas con código de los municipios elegidos
  var porCodigo = enZona.filter(filtroCodigos(prefijos));

  // (b) Respaldo: manzanas sin código cuyo centroide cae en el municipio núcleo
  //     (límite FAO GAUL que contiene el punto 'centro')
  var muni   = MUNICIPIOS.filterBounds(ee.Geometry.Point(c.centro));
  var limite = muni.geometry();
  var porLimite = enZona
    .filter(filtroSinCodigo())
    .filterBounds(limite)
    .map(function (f) {
      return f.set('en_muni', limite.contains(f.geometry().centroid(1), 1));
    })
    .filter(ee.Filter.eq('en_muni', true));

  var manz = porCodigo.merge(porLimite);

  var nCodigo = porCodigo.size().getInfo();
  var nLimite = porLimite.size().getInfo();
  var nTotal  = nCodigo + nLimite;
  print(c.nombre + ' | municipios: ' + municipios.length +
        ' | por código: ' + nCodigo +
        ' | sin código, dentro de ' + muni.aggregate_array('ADM2_NAME').getInfo() + ': ' + nLimite +
        ' | total: ' + nTotal);

  if (nTotal === 0) {
    print('⚠ ' + c.nombre + ': 0 manzanas. NO se exporta. Revisa los códigos o el centro.');
    print('   Manzanas cerca del centro:',
          MANZANAS.filterBounds(ee.Geometry.Point(c.centro).buffer(2000)).limit(3));
    return;
  }
  if (AREA_METRO) {
    // Cuántas manzanas aporta cada municipio (un 0 indica un código a revisar)
    municipios.forEach(function (m) {
      var pf = SOLO_CABECERA ? m + '1' : m;
      print('   ' + m + ': ' + porCodigo.filter(filtroCodigos([pf])).size().getInfo() + ' manzanas');
    });
  }

  // Caja de exportación: mínimo y máximo de los centroides de las manzanas,
  // más un margen. Se calcula con un reductor (barato) en lugar de unir
  // todas las geometrías, que también agota la memoria en ciudades grandes.
  var coords = manz.map(function (f) {
    var xy = f.geometry().centroid(10).coordinates();
    return ee.Feature(null, {lon: xy.get(0), lat: xy.get(1)});
  });
  var lon = coords.reduceColumns(ee.Reducer.minMax(), ['lon']);
  var lat = coords.reduceColumns(ee.Reducer.minMax(), ['lat']);
  var margenGrados = (MARGEN_M + 200) / 111000;   // +200 m por el tamaño de la manzana
  var aoi = ee.Geometry.Rectangle([
    ee.Number(lon.get('min')).subtract(margenGrados),
    ee.Number(lat.get('min')).subtract(margenGrados),
    ee.Number(lon.get('max')).add(margenGrados),
    ee.Number(lat.get('max')).add(margenGrados)
  ], null, false);
  print(c.nombre + ' | caja de exportación:', aoi.bounds());

  // Compuesto Sentinel-2 sin nubes
  var s2 = ee.ImageCollection('COPERNICUS/S2_SR_HARMONIZED')
    .filterBounds(aoi)
    .filterDate(INICIO, FIN);
  print(c.nombre + ' | imágenes Sentinel-2:', s2.size());

  var compuesto = s2
    .linkCollection(csPlus, ['cs_cdf'])
    .map(function (img) {
      // Máscara de nubes; las bandas de 20 m se remuestrean bilineal a la grilla de 10 m
      return img.updateMask(img.select('cs_cdf').gte(UMBRAL_NUBES))
                .select(BANDAS).resample('bilinear');
    })
    .median()
    .clip(aoi);

  // Etiqueta de pobreza rasterizada
  var etiqueta = ee.Image(0).byte()
    .paint(manz.map(asignarNivel), 'nivel')
    .rename('nivel').clip(aoi);

  // Máscara urbana: manzanas elegidas dilatadas
  if (MASCARA_URBANA) {
    var urbano = ee.Image(0).byte().paint(manz, 1)
      .focalMax({radius: DILATACION_M, units: 'meters'})
      .clip(aoi);
    compuesto = compuesto.updateMask(urbano);
  }

  // Control: fracción de la caja con nivel de pobreza (debe ser > 0)
  var pctNivel = etiqueta.gt(0).reduceRegion({
    reducer: ee.Reducer.mean(), geometry: aoi, scale: 100, maxPixels: 1e9
  }).get('nivel');
  print(c.nombre + ' | fracción de la caja con nivel (escala 100 m):', pctNivel);

  // Vista rápida (solo la primera ciudad visible por defecto)
  var visible = (i === 0);
  Map.addLayer(compuesto, {bands: ['B4', 'B3', 'B2'], min: 0, max: 2500},
               c.nombre + ' RGB', visible);
  Map.addLayer(etiqueta.selfMask(),
    {min: 1, max: 5, palette: ['1a9641', 'a6d96a', 'ffffbf', 'fdae61', 'd7191c']},
    c.nombre + ' nivel', visible);
  if (visible) Map.centerObject(aoi, 11);

  // Exportar (11 bandas: las 10 de BANDAS + nivel)
  var sufijo = AREA_METRO ? '_am' : '';
  var salida = compuesto.unmask(0).toUint16().addBands(etiqueta.toUint16());
  Export.image.toDrive({
    image: salida,
    description: c.nombre + sufijo + SUFIJO_ARCHIVO,
    folder: CARPETA_DRIVE,
    region: aoi,
    scale: 10,
    crs: 'EPSG:32618',     // las 12 ciudades caen en UTM 18N (72°W a 78°W)
    maxPixels: 1e10,
    fileFormat: 'GeoTIFF'
  });
  print('✓ ' + c.nombre + sufijo + SUFIJO_ARCHIVO + ': tarea creada en la pestaña Tasks (' +
        (BANDAS.length + 1) + ' bandas).');
}

var aProcesar = CIUDADES.filter(function (c) {
  return SOLO_CIUDAD === '' || c.nombre === SOLO_CIUDAD;
});
if (aProcesar.length === 0) {
  print('⚠ SOLO_CIUDAD = "' + SOLO_CIUDAD + '" no coincide con ninguna ciudad de la lista.');
}
aProcesar.forEach(procesar);

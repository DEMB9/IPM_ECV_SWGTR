function exportar_mapas(capas, archivoRef, prefijo)
% EXPORTAR_MAPAS  Guarda cada campo de capas como <prefijo>_<campo>.tif (una banda), con su
% .tfw y .prj tomados de la georreferencia del GeoTIFF original: se abren directo en QGIS.
info = imfinfo(archivoRef);  info = info(1);
s  = double(info.ModelPixelScaleTag);  tp = double(info.ModelTiepointTag);
x0 = tp(4) - tp(1)*s(1);  y0 = tp(5) + tp(2)*s(2);              % esquina superior izquierda
gk = double(info.GeoKeyDirectoryTag(:)');
K  = reshape(gk(5:4 + 4*gk(4)), 4, [])';                         % [clave, ubicación, n, valor]
wkt = wkt_utm(K(K(:,1) == 3072, 4));                             % 3072 = código EPSG proyectado
for campo = fieldnames(capas)'
    ruta = [prefijo '_' campo{1}];
    escribir_tif([ruta '.tif'], capas.(campo{1}));
    fid = fopen([ruta '.tfw'], 'w');
    fprintf(fid, '%.10f\n', [s(1) 0 0 -s(2) x0 + s(1)/2 y0 - s(2)/2]);  % centro del píxel (1,1)
    fclose(fid);
    if ~isempty(wkt)
        fid = fopen([ruta '.prj'], 'w');  fprintf(fid, '%s', wkt);  fclose(fid);
    end
end
end

function w = wkt_utm(epsg)
% WKT (formato ESRI) de WGS 84 / UTM; gee_ciudades_v3.js exporta en EPSG:32618 (UTM 18N).
if isempty(epsg) || ~any(floor(epsg/100) == [326 327])
    warning('el CRS no es WGS 84 / UTM: no se escribe .prj (asígnalo a mano en QGIS)');
    w = '';  return
end
zona = mod(epsg, 100);  sur = epsg > 32700;  hemisferio = 'N';
if sur, hemisferio = 'S'; end
w = sprintf(['PROJCS["WGS_1984_UTM_Zone_%d%s",GEOGCS["GCS_WGS_1984",DATUM["D_WGS_1984",' ...
    'SPHEROID["WGS_1984",6378137.0,298.257223563]],PRIMEM["Greenwich",0.0],' ...
    'UNIT["Degree",0.0174532925199433]],PROJECTION["Transverse_Mercator"],' ...
    'PARAMETER["False_Easting",500000.0],PARAMETER["False_Northing",%.1f],' ...
    'PARAMETER["Central_Meridian",%.1f],PARAMETER["Scale_Factor",0.9996],' ...
    'PARAMETER["Latitude_Of_Origin",0.0],UNIT["Meter",1.0]]'], ...
    zona, hemisferio, 1e7*sur, 6*zona - 183);
end

function escribir_tif(ruta, A)
% TIFF de una banda: uint8 o float32, comprimido con LZW.
t = Tiff(ruta, 'w');
tag.ImageLength = size(A, 1);  tag.ImageWidth = size(A, 2);
tag.Photometric = Tiff.Photometric.MinIsBlack;
tag.SamplesPerPixel = 1;
tag.PlanarConfiguration = Tiff.PlanarConfiguration.Chunky;
tag.Compression = Tiff.Compression.LZW;
tag.RowsPerStrip = 16;
if isa(A, 'uint8')
    tag.BitsPerSample = 8;   tag.SampleFormat = Tiff.SampleFormat.UInt;
else
    A = single(A);
    tag.BitsPerSample = 32;  tag.SampleFormat = Tiff.SampleFormat.IEEEFP;
end
t.setTag(tag);  t.write(A);  t.close();
end

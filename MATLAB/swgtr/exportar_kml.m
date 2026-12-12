function exportar_kml(ruta, L, nombre)
% EXPORTAR_KML  Lista de campo como KML (Google Earth / Google Maps / QGIS).
% Cada chip es un polígono coloreado por prioridad con un marcador en su centro.
%   L      : struct de la lista de campo (campos prioridad, lat, lon, lat_N, lat_S, lon_O, lon_E,
%            nivel_pred, incert, pct_manzanas, fila, col)
%   nombre : título del documento
fid = fopen(ruta, 'w', 'n', 'UTF-8');
if fid < 0, error('no se pudo abrir %s para escribir', ruta); end
fprintf(fid, '<?xml version="1.0" encoding="UTF-8"?>\n');
fprintf(fid, '<kml xmlns="http://www.opengis.net/kml/2.2">\n<Document>\n<name>%s</name>\n', nombre);
% Estilos: rojo = prioridad alta (primer tercio), naranja = media, amarillo = baja. KML usa aabbggrr.
colores = {'ff1c1cd7', 'ff3d8cfd', 'ff5fe0ff'};
etiq    = {'alta', 'media', 'baja'};
for s = 1:3
    fprintf(fid, ['<Style id="p%d"><LineStyle><color>%s</color><width>2</width></LineStyle>' ...
        '<PolyStyle><color>66%s</color></PolyStyle>' ...
        '<IconStyle><color>%s</color><scale>0.8</scale></IconStyle></Style>\n'], ...
        s, colores{s}, colores{s}(3:end), colores{s});
end
n = numel(L);
for i = 1:n
    s = min(3, 1 + floor(3 * (i - 1) / max(n, 1)));
    desc = sprintf(['Prioridad %d de %d (%s)<br/>Nivel IPM predicho (SWGTR): %d<br/>' ...
        'Incertidumbre: %.3f<br/>Manzanas en el chip: %.0f %%<br/>Chip fila %d, columna %d<br/>' ...
        'Centro: %.6f, %.6f'], L(i).prioridad, n, etiq{s}, L(i).nivel_pred, L(i).incert, ...
        L(i).pct_manzanas, L(i).fila, L(i).col, L(i).lat, L(i).lon);
    fprintf(fid, '<Placemark><name>%d</name><styleUrl>#p%d</styleUrl>\n', L(i).prioridad, s);
    fprintf(fid, '<description><![CDATA[%s]]></description>\n<MultiGeometry>\n', desc);
    fprintf(fid, '<Point><coordinates>%.7f,%.7f,0</coordinates></Point>\n', L(i).lon, L(i).lat);
    fprintf(fid, '<Polygon><outerBoundaryIs><LinearRing><coordinates>\n');
    fprintf(fid, '%.7f,%.7f,0 %.7f,%.7f,0 %.7f,%.7f,0 %.7f,%.7f,0 %.7f,%.7f,0\n', ...
        L(i).lon_O, L(i).lat_N, L(i).lon_E, L(i).lat_N, L(i).lon_E, L(i).lat_S, ...
        L(i).lon_O, L(i).lat_S, L(i).lon_O, L(i).lat_N);
    fprintf(fid, '</coordinates></LinearRing></outerBoundaryIs></Polygon>\n</MultiGeometry>\n</Placemark>\n');
end
fprintf(fid, '</Document>\n</kml>\n');
fclose(fid);
end

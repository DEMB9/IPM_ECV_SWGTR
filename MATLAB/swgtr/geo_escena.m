function G = geo_escena(archivo)
% GEO_ESCENA  Georreferencia del GeoTIFF exportado por gee_ciudades_v3.js (WGS 84 / UTM).
%   G.x0, G.y0 : coordenadas UTM (m) de la esquina superior izquierda de la escena
%   G.sx, G.sy : tamaño del píxel en x y en y (m)
%   G.zona     : zona UTM;  G.sur : true si es hemisferio sur;  G.epsg : código EPSG
% Un píxel (fila r, columna c) tiene su centro en
%   E = x0 + (c - 0.5) * sx,   N = y0 - (r - 0.5) * sy
info = imfinfo(archivo);  info = info(1);
s  = double(info.ModelPixelScaleTag);  tp = double(info.ModelTiepointTag);
G.sx = s(1);  G.sy = s(2);
G.x0 = tp(4) - tp(1) * s(1);
G.y0 = tp(5) + tp(2) * s(2);
gk = double(info.GeoKeyDirectoryTag(:)');
K  = reshape(gk(5:4 + 4*gk(4)), 4, [])';         % [clave, ubicación, n, valor]
G.epsg = K(K(:, 1) == 3072, 4);                   % 3072 = código EPSG proyectado
if isempty(G.epsg) || ~any(floor(G.epsg / 100) == [326 327])
    error('el CRS del GeoTIFF no es WGS 84 / UTM: no se pueden calcular latitud y longitud');
end
G.zona = mod(G.epsg, 100);
G.sur  = G.epsg > 32700;
end

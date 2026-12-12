function [chips, H, W] = cargar_chips(archivo, P)
% CARGAR_CHIPS  Lee el GeoTIFF de Earth Engine (bandas Sentinel-2 + nivel), normaliza las bandas
% y corta la escena en chips de P.CH x P.CH píxeles sin traslape.
% La ÚLTIMA banda del GeoTIFF es el nivel de pobreza; todas las anteriores son predictores.
% Sirve igual para 4 bandas (B2 B3 B4 B8) que para 10 (+ B5 B6 B7 B8A B11 B12).
% Las tres primeras deben ser B2 B3 B4 (la figura RGB de procesar_ciudad usa [3 2 1]).
%   chips(k).image    : CH x CH x B, en [0, 1]
%   chips(k).mask     : nivel de pobreza 1..5 (0 = sin dato)
%   chips(k).centroid : [x y] en metros, relativo a la escena (basta para las distancias)
%   chips(k).fila/col : posición del chip en la grilla
t = Tiff(archivo, 'r');  escena = read(t);  close(t);
nb = size(escena, 3);
if nb < 5
    error('el GeoTIFF tiene %d bandas; se esperan al menos 5 (B2 B3 B4 B8 ... + nivel)', nb);
end
img  = double(escena(:, :, 1:nb-1));
mask = double(escena(:, :, nb));
if any(mask(:) > 5 | mask(:) ~= round(mask(:)))
    error('la última banda no parece el nivel 0..5: revisa el orden de las bandas en la exportación');
end
[H, W, B] = size(img);
valido = all(img > 0, 3);                      % píxeles con dato Sentinel-2 en todas las bandas
if ~any(valido(:)), error('el GeoTIFF no tiene píxeles con dato Sentinel-2'); end
mask(~valido) = 0;

% Normalización por banda (DPTailor de Liu et al.): recorta en los cuantiles 0.1 % y 99.9 %
% de los píxeles con dato y lleva a [0, 1]. Los píxeles sin dato quedan en 0.
X = reshape(img, H*W, B);  v = valido(:);
for b = 1:B
    x = sort(X(v, b));  L = numel(x);
    lo = x(max(ceil(L*0.001), 1));  hi = x(min(floor(L*0.999), L));
    X(v, b) = (min(max(X(v, b), lo), hi) - lo) / max(hi - lo, eps);
end
X(~v, :) = 0;
img = reshape(X, H, W, B);

% Chips con al menos P.MIN_ETIQ de píxeles con nivel
PIXEL_M = 10;                                  % Sentinel-2 (scale: 10 en la exportación)
chips = struct('image', {}, 'mask', {}, 'centroid', {}, 'fila', {}, 'col', {});
for i = 1:floor(H / P.CH)
    for j = 1:floor(W / P.CH)
        r = (i-1)*P.CH + (1:P.CH);  c = (j-1)*P.CH + (1:P.CH);
        m = mask(r, c);
        if mean(m(:) > 0) < P.MIN_ETIQ, continue; end
        if P.EXIGIR_5 && numel(unique(m(m > 0))) < 5, continue; end
        chips(end+1) = struct('image', img(r, c, :), 'mask', m, ...
            'centroid', [j-0.5, i-0.5] * P.CH * PIXEL_M, 'fila', i, 'col', j); %#ok<AGROW>
    end
end
fprintf('Escena %d x %d px (%.1f x %.1f km), %d bandas: %.0f %% con imagen, %.0f %% con nivel -> %d de %d chips válidos\n', ...
    H, W, H*PIXEL_M/1e3, W*PIXEL_M/1e3, B, 100*mean(v), 100*mean(mask(:) > 0), ...
    numel(chips), floor(H/P.CH) * floor(W/P.CH));
end
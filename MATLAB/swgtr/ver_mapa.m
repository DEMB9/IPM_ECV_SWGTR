function ver_mapa(ciudad)
% VER_MAPA  Imagen Sentinel-2 (RGB), IPM observado (DANE), estimado (SWGTR) e incertidumbre
% de una ciudad. Los cuatro paneles hacen zoom juntos.
%   ver_mapa('medellin')
raiz      = fileparts(fileparts(mfilename('fullpath')));
dirMapas  = fullfile(raiz, 'resultados', 'mapas');
dirS2     = fullfile(raiz, 'datos');   % carpeta donde está <ciudad>_s2_2018_2019.tif
bandasRGB = [3 2 1];                   % posición de las bandas R (B4), G (B3), B (B2) en el .tif

leer = @(capa) double(imread(fullfile(dirMapas, [ciudad '_' capa '.tif'])));
verdad = leer('verdad');  pred = leer('pred');  incert = leer('incert');
paleta = [1 1 1; 0.10 0.59 0.25; 0.65 0.85 0.42; 1 1 0.75; 0.99 0.68 0.38; 0.84 0.10 0.11];  % sin dato, 1..5
figure('Name', ciudad, 'Color', 'w');

% --- Imagen satelital sin máscara ---
ax(1) = subplot(2, 2, 1);
archivoS2 = fullfile(dirS2, [ciudad '_s2_2018_2019.tif']);
hayS2 = isfile(archivoS2);
if hayS2
    cubo = double(imread(archivoS2));
    rgb  = cubo(:, :, bandasRGB);
    if ~isequal(size(rgb, [1 2]), size(verdad))      % misma grilla que los mapas
        warning('La imagen S2 (%dx%d) no coincide con los mapas (%dx%d); se reescala.', ...
            size(rgb, 1), size(rgb, 2), size(verdad, 1), size(verdad, 2));
        rgb = imresize(rgb, size(verdad), 'bilinear');
    end
    image(estirar(rgb));
    title('Sentinel-2 2018--2019 (color verdadero)');
else
    text(0.5, 0.5, sprintf('No se encontró\n%s', archivoS2), ...
        'HorizontalAlignment', 'center', 'Interpreter', 'none');
    title('Sentinel-2');
end
axis image off;

% --- IPM observado ---
ax(2) = subplot(2, 2, 2);  imagesc(verdad, [0 5]);  colormap(ax(2), paleta);
axis image off;  title('IPM observado (DANE)');

% --- IPM estimado ---
ax(3) = subplot(2, 2, 3);  imagesc(pred, [0 5]);  colormap(ax(3), paleta);
axis image off;  title('IPM estimado (SWGTR)');
colorbar('Ticks', (0.5:6) * 5/6, 'TickLabels', {'s/d', '1', '2', '3', '4', '5'});

% --- Incertidumbre ---
ax(4) = subplot(2, 2, 4);  h = imagesc(incert, [0 0.5]);  set(h, 'AlphaData', double(~isnan(incert)));
colormap(ax(4), parula);  axis image off;  colorbar;  title('Incertidumbre');

if hayS2, linkaxes(ax); else, linkaxes(ax(2:4)); end
end

function out = estirar(img)
% Estira cada banda entre sus percentiles 2 y 98 para que la imagen no se vea oscura.
out = zeros(size(img));
for b = 1:size(img, 3)
    banda = img(:, :, b);
    v = sort(banda(isfinite(banda)));
    if isempty(v), continue; end
    lo = v(max(1, round(0.02 * numel(v))));
    hi = v(max(1, round(0.98 * numel(v))));
    out(:, :, b) = min(max((banda - lo) / max(hi - lo, eps), 0), 1);
end
out(~isfinite(out)) = 1;   % píxeles sin dato en blanco
end
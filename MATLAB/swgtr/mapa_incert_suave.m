%% mapa_incert_suave.m - Mapa de incertidumbre "suave" (1 - max(prob)) de toda la ciudad
% Reusa los modelo_<ciudad>.mat de resultados/todos_los_chips (no reentrena): para cada chip de la
% ciudad, sus vecinos de entrenamiento votan con voto_vecinos_suave.m (un chip nunca se vota a sí
% mismo), y se guarda la incertidumbre suave en mapas/<ciudad>_incert_suave.mat (variable U, single,
% del tamaño de la escena; NaN fuera de las manzanas), para las figuras del paper.
clear; clc;
aqui = fileparts(mfilename('fullpath'));  base = fileparts(aqui);
addpath(aqui);
CARPETA = fullfile(base, 'resultados', 'todos_los_chips');
SUFIJO  = '_s2_2018_2019';
a = dir(fullfile(CARPETA, 'modelo_*.mat'));
for k = 1:numel(a)
    S = load(fullfile(CARPETA, a(k).name));
    archivo = fullfile(base, 'datos', [S.ciudad SUFIJO '.tif']);
    [chips, H, W] = cargar_chips(archivo, S.P);
    U = nan(H, W, 'single');
    for j = 1:numel(chips)
        ch = chips(j);
        [~, inc] = voto_vecinos_suave(ch, S.centroides, S.M, S.P);
        u = single(inc.suave);  u(ch.mask == 0) = NaN;
        r = (ch.fila-1)*S.P.CH + (1:S.P.CH);  c = (ch.col-1)*S.P.CH + (1:S.P.CH);
        U(r, c) = u;
    end
    save(fullfile(CARPETA, 'mapas', [S.ciudad '_incert_suave.mat']), 'U', '-v7');
    fprintf('%s: %d chips, incertidumbre suave media %.3f\n', S.ciudad, numel(chips), mean(U(:), 'omitnan'));
end

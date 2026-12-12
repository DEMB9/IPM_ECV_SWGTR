%% escenario_aplicado.m - Mapa del escenario aplicado: Solo ECV frente a ECV + SWGTR
% Simula cómo se usaría el modelo en la práctica, sin censo:
%   1. Se "encuesta" una fracción de los chips al azar (FRAC, p. ej. 20 %). Esos chips
%      quedan con su nivel observado.
%   2. El resto de la ciudad se estima de dos formas, con los MISMOS chips encuestados:
%        Solo ECV     : cada chip recibe el nivel de los encuestados más cercanos (IDW,
%                       voto 1/d^2 de los U vecinos, píxel por píxel).
%        ECV + SWGTR  : los mismos vecinos votan, pero cada uno aplica su GTR a la imagen
%                       del chip que se estima.
%   3. Métricas en los chips NO encuestados de toda la ciudad y una figura de una ventana
%      de VENTANA_PX x VENTANA_PX píxeles (imagen, censo, Solo ECV, ECV + SWGTR), con los
%      chips encuestados marcados.
%
% Diferencia con escenarios_ciudad.m / revoto_ciudad.m: aquí solo votan los chips
% encuestados (no se usa el censo de los otros pliegues). Es la versión "aplicada".
%
% Requiere: haber corrido correr_ciudades.m con SUFIJO = '_s2_2018_2019' y
% SUBCARPETA = 'todos_los_chips' (usa resultados/todos_los_chips/modelo_<ciudad>.mat).
% Los GTR se toman de ese archivo, así que solo pueden quedar encuestados los chips que
% fueron de entrenamiento allí (el 72.8 %, escogidos al azar): el sorteo sigue siendo al azar.
%
% Salidas en resultados/escenario_aplicado/:
%   <ciudad>_escenario_aplicado.mat   mapas completos (PI = Solo ECV, PS = ECV + SWGTR,
%                                     ENC = chips encuestados, V = censo) y métricas
%   <ciudad>_escenario_aplicado.png   figura de la ventana elegida
%   resumen_escenario_aplicado.csv    una fila por ciudad y sorteo
clear; clc; close all;

aqui = fileparts(mfilename('fullpath'));
base = fileparts(aqui);
addpath(aqui, fullfile(base, 'GTR-master', 'demo_GTR'), ...
        fullfile(base, 'GTR-master', 'demo_GTR', 'tensor_toolbox_2.6'));
dirDatos  = fullfile(base, 'datos');
dirModelo = fullfile(base, 'resultados', 'todos_los_chips');
dirSal    = fullfile(base, 'resultados', 'escenario_aplicado');
if ~exist(dirSal, 'dir'), mkdir(dirSal); end

%% Parámetros
CIUDADES   = {'barranquilla', 'medellin'};   % cualquiera de las 12
SUFIJO     = '_s2_2018_2019';
FRAC       = 0.20;      % fracción de chips encuestados
REPS       = 1;         % sorteos por ciudad (la figura usa el primero)
SEMILLA    = 1;
VENTANA_PX = 192;       % lado de la ventana de la figura (192 px = 6 x 6 chips = 1.9 km)
VENTANA    = struct();  % ventana fija por ciudad, p. ej. VENTANA.medellin = [97 897] (fila, col
                        % de la esquina superior izquierda, en píxeles). Vacío = se elige sola.

%% Bucle por ciudad
resumen = table();
for ic = 1:numel(CIUDADES)
    ciudad = CIUDADES{ic};
    fprintf('\n===== %s =====\n', ciudad);
    mdl = load(fullfile(dirModelo, ['modelo_' ciudad '.mat']), 'M', 'centroides', 'P');
    P = mdl.P;
    [chips, H, W] = cargar_chips(fullfile(dirDatos, [ciudad SUFIJO '.tif']), P);
    n = numel(chips);
    cen = vertcat(chips.centroid);
    [tieneGTR, loc] = ismember(cen, mdl.centroides, 'rows');
    k = round(FRAC * n);
    fprintf('%d chips, %d con GTR guardado; se encuestan %d (%.0f %%)\n', n, nnz(tieneGTR), k, 100*FRAC);

    % mapas de referencia (censo e imagen RGB) armados con los chips
    V = zeros(H, W);  RGB = zeros(H, W, 3);
    for t = 1:n
        [rr, cc] = filas_cols(chips(t), P.CH);
        V(rr, cc) = chips(t).mask;
        RGB(rr, cc, :) = chips(t).image(:, :, [3 2 1]);
    end

    for rep = 1:REPS
        rng(SEMILLA * 1000 + rep);
        cand = find(tieneGTR);
        enc  = cand(randperm(numel(cand), k));
        esEnc = false(n, 1);  esEnc(enc) = true;
        E  = chips(enc);                 % chips encuestados (votan)
        ME = mdl.M(loc(enc));            % sus GTR

        PI = zeros(H, W);  PS = zeros(H, W);  ENC = false(H, W);
        yT = [];  pI = [];  pS = [];
        tic;
        for t = 1:n
            [rr, cc] = filas_cols(chips(t), P.CH);
            if esEnc(t)
                PI(rr, cc) = chips(t).mask;  PS(rr, cc) = chips(t).mask;  ENC(rr, cc) = true;
                continue
            end
            pidw = voto_vecinos(chips(t), E, [], P);    % Solo ECV: nivel observado de cada vecino
            psw  = voto_vecinos(chips(t), E, ME, P);    % ECV + SWGTR: GTR de cada vecino
            PI(rr, cc) = pidw;  PS(rr, cc) = psw;
            m = chips(t).mask > 0;
            yT = [yT; chips(t).mask(m)]; pI = [pI; pidw(m)]; pS = [pS; psw(m)]; %#ok<AGROW>
            if mod(t, 200) == 0, fprintf('  %d/%d chips (%.0f s)\n', t, n, toc); end
        end
        gI = metricas(yT, pI);  gS = metricas(yT, pS);
        fprintf('Sorteo %d  Solo ECV   : OA %.3f  KI %.3f  MAE %.3f\n', rep, gI.OA, gI.KI, gI.MAE);
        fprintf('Sorteo %d  ECV + SWGTR: OA %.3f  KI %.3f  MAE %.3f\n', rep, gS.OA, gS.KI, gS.MAE);
        resumen = [resumen; table({ciudad}, rep, n, k, FRAC, gI.OA, gI.KI, gI.MAE, gS.OA, gS.KI, gS.MAE, ...
            'VariableNames', {'ciudad', 'sorteo', 'n_chips', 'k_encuestados', 'frac', ...
            'OA_ECV', 'KI_ECV', 'MAE_ECV', 'OA_ECV_SWGTR', 'KI_ECV_SWGTR', 'MAE_ECV_SWGTR'})]; %#ok<AGROW>

        if rep > 1, continue; end
        save(fullfile(dirSal, [ciudad '_escenario_aplicado.mat']), 'PI', 'PS', 'ENC', 'V', ...
            'gI', 'gS', 'enc', 'FRAC', 'SEMILLA', '-v7');

        %% Ventana de la figura
        S = VENTANA_PX;
        if isfield(VENTANA, ciudad)
            i0 = VENTANA.(ciudad)(1);  j0 = VENTANA.(ciudad)(2);
        else
            [i0, j0] = elegir_ventana(V, PI, PS, ENC, S, P.CH);
        end
        r = i0:i0+S-1;  c = j0:j0+S-1;
        dibujar(ciudad, RGB(r, c, :), V(r, c), PI(r, c), PS(r, c), ENC(r, c), P.CH, S, ...
                fullfile(dirSal, [ciudad '_escenario_aplicado.png']), FRAC);
        fprintf('Figura: ventana fila %d, col %d\n', i0, j0);
    end
end
writetable(resumen, fullfile(dirSal, 'resumen_escenario_aplicado.csv'));
disp(resumen);

%% ------------------------------------------------------------------------------------
function [rr, cc] = filas_cols(ch, CH)
% filas y columnas del chip en la escena (cargar_chips guarda su fila y columna de chip)
rr = (ch.fila - 1)*CH + (1:CH);  cc = (ch.col - 1)*CH + (1:CH);
end

function [i0, j0] = elegir_ventana(V, PI, PS, ENC, S, CH)
% Ventana con pobreza (nivel 1 <= 70 %), al menos la mitad con manzana y un 30 % sin
% encuestar, donde se vea la diferencia: puntaje = (acierto SWGTR - acierto ECV) + 0.5 acierto SWGTR
[H, W] = size(V);  mejor = -inf;  i0 = 1;  j0 = 1;
for i = 1:CH:H-S+1
    for j = 1:CH:W-S+1
        v = V(i:i+S-1, j:j+S-1);  e = ENC(i:i+S-1, j:j+S-1);
        kk = v > 0 & ~e;
        if mean(v(:) > 0) < 0.5 || nnz(kk) < 0.3 * S^2, continue; end
        y = v(kk);
        if mean(y == 1) > 0.7, continue; end
        a = PI(i:i+S-1, j:j+S-1);  b = PS(i:i+S-1, j:j+S-1);
        accI = mean(a(kk) == y);  accS = mean(b(kk) == y);
        sc = (accS - accI) + 0.5 * accS;
        if sc > mejor, mejor = sc;  i0 = i;  j0 = j; end
    end
end
end

function dibujar(ciudad, rgb, v, pI, pS, e, CH, S, archivo, FRAC)
cmap = [1 1 1; 0.102 0.588 0.255; 0.651 0.851 0.416; 1 1 0.749; 0.992 0.682 0.380; 0.843 0.098 0.110];
for b = 1:3                                      % estiramiento de contraste solo para mostrar
    x = rgb(:, :, b);  ok = x > 0;
    if any(ok(:))
        xs = sort(x(ok));  L = numel(xs);                % percentiles 1 y 99.5 sin toolbox
        q = [xs(max(ceil(0.01*L), 1)), xs(max(ceil(0.995*L), 1))];
        rgb(:, :, b) = min(max((x - q(1)) / max(q(2) - q(1), eps), 0), 1);
    end
end
pI(v == 0) = 0;  pS(v == 0) = 0;
kk = v > 0 & ~e;
accI = mean(pI(kk) == v(kk));  maeI = mean(abs(pI(kk) - v(kk)));
accS = mean(pS(kk) == v(kk));  maeS = mean(abs(pS(kk) - v(kk)));
paneles = {rgb, 'Imagen Sentinel-2'; v, 'Observado en el censo 2018'; ...
           pI, sprintf('Solo ECV: acierta %.0f %%, MAE %.2f', 100*accI, maeI); ...
           pS, sprintf('ECV + SWGTR: acierta %.0f %%, MAE %.2f', 100*accS, maeS)};
f = figure('Visible', 'off', 'Position', [100 100 1100 1150]);
for q = 1:4
    subplot(2, 2, q);
    if q == 1, image(paneles{q, 1}); else, image(paneles{q, 1} + 1); colormap(gca, cmap); end
    axis image off; hold on;
    for ci = 0:S/CH-1                              % recuadros negros = chips encuestados
        for cj = 0:S/CH-1
            if e(ci*CH + 1, cj*CH + 1)
                rectangle('Position', [cj*CH + 0.5, ci*CH + 0.5, CH, CH], 'EdgeColor', 'k', 'LineWidth', 2);
            end
        end
    end
    title(paneles{q, 2}, 'FontWeight', 'normal');
end
sgtitle(sprintf(['%s: se encuesta el %.0f %% de los chips al azar (recuadros negros) y el resto ' ...
    'se estima. Ventana de %.1f km'], ciudad, 100*FRAC, S * 10 / 1000), 'Interpreter', 'none');
print(f, archivo, '-dpng', '-r150');
close(f);
end

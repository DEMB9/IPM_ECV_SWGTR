%% escenarios_muestreo.m - ¿Dónde ir a encuestar? Solo SWGTR vs. híbrido vs. solo muestreo (ECV)
% Compara tres maneras de conocer el nivel de IPM de una ciudad. La máscara del DANE (IPM por
% manzana, CNPV 2018) hace de verdad: es lo que encontraría la encuesta si fuera a medir.
%   1. Solo SWGTR : el modelo predice toda la ciudad; no hay trabajo de campo.
%   2. Híbrido    : el SWGTR predice todo y se encuestan los chips con incertidumbre mayor que
%                   un umbral tau; en esos chips se usa lo encuestado (la máscara).
%   3. Solo ECV   : se encuestan k chips al azar, sin mirar la imagen, y el resto se completa
%                   por IDW desde lo conocido. Recibe el mismo número k de chips que el híbrido.
% Evaluación con validación cruzada espacial por bloques: cada chip se predice con un modelo que
% no vio su bloque ni (con P.BUFFER) el anillo de chips que lo rodea.
%
% Requiere GTR-master/demo_GTR (trr_train, trr_test y tensor_toolbox_2.6). Solo MATLAB base.
% Salidas en resultados/escenarios/:
%   <ciudad>_curvas.csv        los tres escenarios según el % de chips encuestados
%   <ciudad>_curvas.png        la misma comparación en figura
%   <ciudad>_resumen_tau.csv   los tres escenarios con el umbral P.TAU
%   <ciudad>_lista_campo.csv   chips a encuestar (incertidumbre > P.TAU) con latitud y longitud
%   <ciudad>_lista_campo.kml   los mismos chips para Google Earth / Google Maps / QGIS
%   <ciudad>_escenarios.mat    parámetros, partición, predicciones fuera de pliegue y tablas
clear; clc; close all;

aqui = fileparts(mfilename('fullpath'));                       % esta carpeta (swgtr)
base = fileparts(aqui);                                         % carpeta MATLAB
addpath(aqui, fullfile(base, 'GTR-master', 'demo_GTR'), ...
        fullfile(base, 'GTR-master', 'demo_GTR', 'tensor_toolbox_2.6'));
dirSal = fullfile(base, 'resultados', 'escenarios');
if ~exist(dirSal, 'dir'), mkdir(dirSal); end

%% Parámetros
P.CIUDAD    = 'bogota';
P.ARCHIVO   = fullfile(base, 'datos', [P.CIUDAD '_s2_2018_2019.tif']);
% Chips y modelo (los mismos de correr_ciudades.m, salvo P.EXIGIR_5)
P.CH        = 96;      % lado del chip: 96 px x 10 m = 960 m
P.MIN_ETIQ  = 0.05;    % fracción mínima de píxeles con manzana para usar el chip
P.EXIGIR_5  = false;   % false: en campo no se sabe de antemano qué niveles tiene un chip
P.MAX_CHIPS = inf;     % tope de chips (p. ej. 150 para una prueba rápida)
P.U         = 32;      % vecinos que votan
P.ALPHA     = 2;       % exponente de la distancia inversa
P.WIN       = [9 9];   % ventana alrededor de cada píxel
P.N_CLASE   = 300;     % píxeles por nivel para cada GTR local
P.LAMBDA    = 1e-3;    % penalización ridge del GTR
P.NEG       = 1;       % coeficientes espaciales no negativos
P.SEMILLA   = 1;       % semilla de la partición y del muestreo
% Partición espacial
P.BLOQUE    = 3;       % bloques de 3 x 3 chips (unos 2.9 km con chips de 960 m)
P.K         = 5;       % pliegues de la validación cruzada
P.BUFFER    = 1;       % anillo de chips alrededor del pliegue de prueba que no entrena (0 = sin anillo)
% Escenarios
P.INCERT    = '1-n';   % incertidumbre por píxel: '1-n' = 1 - fracción de votos del nivel ganador
                       %                          'paper' = sqrt(n(1-n)), como en ver_mapa
P.TAU       = 0.5;     % umbral de incertidumbre del chip para mandarlo a encuestar
P.FRACS     = 0:0.05:0.5;  % fracciones de chips encuestados para las curvas
P.REPS      = 30;      % repeticiones del muestreo aleatorio (solo ECV)
P.ECV_CON_CENSO = true;    % true: la ECV interpola desde los chips de entrenamiento y los
                           % encuestados (misma información de base que el SWGTR)
                           % false: solo desde los chips encuestados
P.FIGURA    = true;

%% 1. Chips y partición por bloques
fprintf('===== %s =====\n', upper(P.CIUDAD));
[chips, H, W] = cargar_chips(P.ARCHIVO, P);
G = geo_escena(P.ARCHIVO);
rng(P.SEMILLA);
if numel(chips) > P.MAX_CHIPS, chips = chips(sort(randperm(numel(chips), P.MAX_CHIPS))); end
n = numel(chips);
if n < 4 * P.K, error('solo %d chips válidos para %d pliegues', n, P.K); end
pliegue = particion_bloques(chips, P);  pliegue = pliegue(:);
f = [chips.fila]';  c = [chips.col]';
entrena = false(n, P.K);                       % entrena(i, k): el chip i entrena el pliegue k
for k = 1:P.K
    enK = pliegue == k;
    cerca = false(n, 1);
    if P.BUFFER > 0
        fk = f(enK);  ck = c(enK);
        for i = find(~enK)'
            cerca(i) = any(max(abs(fk - f(i)), abs(ck - c(i))) <= P.BUFFER);
        end
    end
    entrena(:, k) = ~enK & ~cerca;
end
cen = vertcat(chips.centroid);
D = sqrt((cen(:, 1) - cen(:, 1)').^2 + (cen(:, 2) - cen(:, 2)').^2);
dmin = zeros(n, 1);
for i = 1:n, dmin(i) = min(D(i, entrena(:, pliegue(i)))); end
fprintf('Chips: %d en %d pliegues (bloques de %d x %d chips, anillo de %d)\n', ...
    n, P.K, P.BLOQUE, P.BLOQUE, P.BUFFER);
for k = 1:P.K
    fprintf('  pliegue %d: %3d de prueba, %3d entrenan, %3d en el anillo\n', k, ...
        sum(pliegue == k), sum(entrena(:, k)), sum(pliegue ~= k & ~entrena(:, k)));
end
fprintf('Distancia mediana de un chip al chip de entrenamiento más cercano: %.0f m (lado %d m)\n', ...
    median(dmin), P.CH * G.sx);

%% 2. Un GTR por chip (cada GTR solo usa los píxeles de su chip: no depende del pliegue)
fprintf('Ajustando %d GTR locales...\n', n);
rng(0);  tic;
M = cell(n, 1);
for j = 1:n
    M{j} = gtr_entrenar(chips(j), P.N_CLASE, P);
    if mod(j, 100) == 0, fprintf('  %d/%d\n', j, n); end
end
fprintf('Ajuste: %.0f s\n', toc);

%% 3. SWGTR fuera de pliegue: a cada chip lo votan los chips de entrenamiento de su pliegue
fprintf('Prediciendo los %d chips fuera de pliegue...\n', n);
tic;
nPix = P.CH^2;
Y = zeros(nPix, n);  Ysw = zeros(nPix, n);  Ipx = zeros(nPix, n);
for i = 1:n
    tr = find(entrena(:, pliegue(i)));
    [pred, unc, nG] = voto_vecinos(chips(i), chips(tr), M(tr), P);
    Y(:, i) = chips(i).mask(:);  Ysw(:, i) = pred(:);
    if strcmp(P.INCERT, 'paper'), Ipx(:, i) = unc(:); else, Ipx(:, i) = 1 - nG(:); end
    if mod(i, 100) == 0, fprintf('  %d/%d\n', i, n); end
end
fprintf('Predicción: %.0f s\n', toc);
hayMz = Y > 0;                                 % píxeles con manzana (en campo: cartografía DANE)
incChip = sum(Ipx .* hayMz, 1) ./ max(sum(hayMz, 1), 1);    % incertidumbre media de cada chip
s = sort(incChip);  q = @(p) s(max(1, round(p * n)));
fprintf('Incertidumbre de los chips (%s): mín %.3f | p25 %.3f | mediana %.3f | p75 %.3f | máx %.3f\n', ...
    P.INCERT, s(1), q(0.25), q(0.5), q(0.75), s(end));

%% 4. Escenarios según el número de chips encuestados
Yoh = zeros(nPix * 5, n, 'single');            % máscaras en one-hot para el IDW
for j = 1:n, Yoh(:, j) = reshape(single(Y(:, j) == 1:5), [], 1); end
mayorK = zeros(1, P.K);                        % nivel más frecuente en el entrenamiento de cada pliegue
for k = 1:P.K, e = Y(:, entrena(:, k));  mayorK(k) = mode(e(e > 0)); end
[~, ordenInc] = sort(incChip, 'descend');
permR = zeros(P.REPS, n);                      % una permutación por repetición: muestras anidadas
for r = 1:P.REPS, rng(P.SEMILLA * 1000 + r);  permR(r, :) = randperm(n); end
ladoKm = P.CH * G.sx / 1e3;
vacio = struct('escenario', '', 'frac', NaN, 'k_chips', NaN, 'km2', NaN, 'tau', NaN, ...
    'OA', NaN, 'AA', NaN, 'KI', NaN, 'MAE', NaN, 'OA_p05', NaN, 'OA_p95', NaN, ...
    'KI_p05', NaN, 'KI_p95', NaN, 'MAE_p05', NaN, 'MAE_p95', NaN);

curvas = vacio;
m = metricas(Y, Ysw);
curvas.escenario = 'Solo SWGTR';  curvas.frac = 0;  curvas.k_chips = 0;  curvas.km2 = 0;
curvas.OA = m.OA;  curvas.AA = m.AA;  curvas.KI = m.KI;  curvas.MAE = m.MAE;
fprintf('\nSolo SWGTR:  OA %.3f  AA %.3f  KI %.3f  MAE %.3f\n', m.OA, m.AA, m.KI, m.MAE);

fprintf('\n%6s %6s | %-29s | %-29s\n', '% chip', 'k', 'Híbrido (OA KI MAE)', 'Solo ECV, media (OA KI MAE)');
tic;
for a = 1:numel(P.FRACS)
    k = round(P.FRACS(a) * n);
    % Híbrido: se encuestan los k chips más inciertos
    enc = false(1, n);  enc(ordenInc(1:k)) = true;
    Yh = Ysw;  Yh(:, enc) = Y(:, enc);
    mh = metricas(Y, Yh);
    fh = vacio;  fh.escenario = 'Hibrido';  fh.frac = P.FRACS(a);  fh.k_chips = k;
    fh.km2 = k * ladoKm^2;  fh.OA = mh.OA;  fh.AA = mh.AA;  fh.KI = mh.KI;  fh.MAE = mh.MAE;
    if k > 0, fh.tau = incChip(ordenInc(k)); end
    % Solo ECV: k chips al azar, IDW para el resto
    R = nan(P.REPS, 4);
    if k > 0 || P.ECV_CON_CENSO
        for r = 1:P.REPS
            enc = false(n, 1);  enc(permR(r, 1:k)) = true;
            if ~P.ECV_CON_CENSO
                e = Y(:, enc);  mayor = mode(e(e > 0));
            end
            Ye = Y;
            for i = find(~enc)'
                if P.ECV_CON_CENSO
                    V = entrena(:, pliegue(i)) | enc;  mayor = mayorK(pliegue(i));
                else
                    V = enc;
                end
                Ye(:, i) = idw_chips(i, V, D, Yoh, P, mayor);
            end
            me = metricas(Y, Ye);
            R(r, :) = [me.OA me.AA me.KI me.MAE];
            if k == 0, R(2:end, :) = repmat(R(1, :), P.REPS - 1, 1); break; end  % sin azar
        end
    end
    Rs = sort(R, 1);  q05 = Rs(max(1, round(0.05 * P.REPS)), :);  q95 = Rs(max(1, round(0.95 * P.REPS)), :);
    fe = vacio;  fe.escenario = 'Solo ECV';  fe.frac = P.FRACS(a);  fe.k_chips = k;  fe.km2 = k * ladoKm^2;
    mR = mean(R, 1);
    fe.OA = mR(1);  fe.AA = mR(2);  fe.KI = mR(3);  fe.MAE = mR(4);
    fe.OA_p05 = q05(1);  fe.OA_p95 = q95(1);  fe.KI_p05 = q05(3);  fe.KI_p95 = q95(3);
    fe.MAE_p05 = q05(4);  fe.MAE_p95 = q95(4);
    curvas = [curvas; fh; fe]; %#ok<AGROW>
    fprintf('%5.0f%% %6d | %.3f  %.3f  %.3f %9s | %.3f  %.3f  %.3f\n', 100 * P.FRACS(a), k, ...
        mh.OA, mh.KI, mh.MAE, '', fe.OA, fe.KI, fe.MAE);
end
fprintf('Escenarios: %.0f s\n', toc);
escribir_csv(fullfile(dirSal, [P.CIUDAD '_curvas.csv']), curvas);

%% 5. Los tres escenarios con el umbral P.TAU
encTau = incChip > P.TAU;
kTau = sum(encTau);
fprintf('\nUmbral tau = %.3f: %d de %d chips (%.0f %%, %.1f km2) van a encuesta\n', ...
    P.TAU, kTau, n, 100 * kTau / n, kTau * ladoKm^2);
if kTau == 0
    warning('ningún chip supera tau = %.3f: bájalo (ver los cuantiles de incertidumbre arriba)', P.TAU);
end
Yh = Ysw;  Yh(:, encTau) = Y(:, encTau);
mh = metricas(Y, Yh);
R = nan(P.REPS, 4);
for r = 1:P.REPS
    enc = false(n, 1);  enc(permR(r, 1:kTau)) = true;
    if ~P.ECV_CON_CENSO
        if kTau == 0, break; end
        e = Y(:, enc);  mayor = mode(e(e > 0));
    end
    Ye = Y;
    for i = find(~enc)'
        if P.ECV_CON_CENSO
            V = entrena(:, pliegue(i)) | enc;  mayor = mayorK(pliegue(i));
        else
            V = enc;
        end
        Ye(:, i) = idw_chips(i, V, D, Yoh, P, mayor);
    end
    me = metricas(Y, Ye);  R(r, :) = [me.OA me.AA me.KI me.MAE];
end
mR = mean(R, 1);
resumen = struct('escenario', {'Solo SWGTR', 'Hibrido', 'Solo ECV'}, ...
    'tau', {NaN, P.TAU, NaN}, 'k_chips', {0, kTau, kTau}, ...
    'pct_chips', {0, 100 * kTau / n, 100 * kTau / n}, 'km2', {0, kTau * ladoKm^2, kTau * ladoKm^2}, ...
    'OA', {curvas(1).OA, mh.OA, mR(1)}, 'AA', {curvas(1).AA, mh.AA, mR(2)}, ...
    'KI', {curvas(1).KI, mh.KI, mR(3)}, 'MAE', {curvas(1).MAE, mh.MAE, mR(4)});
fprintf('%-12s %6s %6s %6s %6s\n', '', 'OA', 'AA', 'KI', 'MAE');
for e = resumen
    fprintf('%-12s %6.3f %6.3f %6.3f %6.3f\n', e.escenario, e.OA, e.AA, e.KI, e.MAE);
end
escribir_csv(fullfile(dirSal, [P.CIUDAD '_resumen_tau.csv']), resumen);

%% 6. Lista de campo: chips con incertidumbre > tau, del más incierto al menos incierto
[~, o] = sort(incChip(encTau), 'descend');
idx = find(encTau);  idx = idx(o);
lista = struct('prioridad', {}, 'lat', {}, 'lon', {}, 'incert', {}, 'nivel_pred', {}, ...
    'pct_manzanas', {}, 'fila', {}, 'col', {}, 'pliegue', {}, 'lat_N', {}, 'lat_S', {}, ...
    'lon_O', {}, 'lon_E', {}, 'google_maps', {}, 'nivel_dane_sim', {});
for t = 1:numel(idx)
    i = idx(t);
    xO = G.x0 + (chips(i).col - 1) * P.CH * G.sx;   xE = xO + P.CH * G.sx;     % bordes en UTM
    yN = G.y0 - (chips(i).fila - 1) * P.CH * G.sy;  yS = yN - P.CH * G.sy;
    [lat, lon]   = utm_a_geo((xO + xE) / 2, (yN + yS) / 2, G.zona, G.sur);
    [latN, lonO] = utm_a_geo(xO, yN, G.zona, G.sur);
    [latS, lonE] = utm_a_geo(xE, yS, G.zona, G.sur);
    mz = hayMz(:, i);
    lista(t).prioridad = t;            lista(t).lat = lat;          lista(t).lon = lon;
    lista(t).incert = incChip(i);      lista(t).nivel_pred = mode(Ysw(mz, i));
    lista(t).pct_manzanas = 100 * mean(mz);
    lista(t).fila = chips(i).fila;     lista(t).col = chips(i).col;  lista(t).pliegue = pliegue(i);
    lista(t).lat_N = latN;  lista(t).lat_S = latS;  lista(t).lon_O = lonO;  lista(t).lon_E = lonE;
    lista(t).google_maps = sprintf('https://www.google.com/maps?q=%.6f,%.6f', lat, lon);
    lista(t).nivel_dane_sim = mode(Y(mz, i));   % solo para la simulación: en campo no se conoce
end
if ~isempty(lista)
    escribir_csv(fullfile(dirSal, [P.CIUDAD '_lista_campo.csv']), lista);
    exportar_kml(fullfile(dirSal, [P.CIUDAD '_lista_campo.kml']), lista, ...
        sprintf('%s: chips a encuestar (incertidumbre > %.2f)', P.CIUDAD, P.TAU));
    fprintf('\nLista de campo: %d chips. Los 5 primeros:\n', numel(lista));
    fprintf('%4s %11s %12s %7s %6s\n', '#', 'latitud', 'longitud', 'incert', 'nivel');
    for t = 1:min(5, numel(lista))
        fprintf('%4d %11.6f %12.6f %7.3f %6d\n', t, lista(t).lat, lista(t).lon, ...
            lista(t).incert, lista(t).nivel_pred);
    end
end

%% 7. Figura
if P.FIGURA
    esc = {curvas.escenario};
    H_ = curvas(strcmp(esc, 'Hibrido'));  E_ = curvas(strcmp(esc, 'Solo ECV'));
    x = 100 * [H_.frac];
    fg = figure('Color', 'w', 'Position', [100 100 1000 420]);
    nombresM = {'KI', 'MAE'};  titulos = {'Kappa (más es mejor)', 'Error absoluto medio en niveles (menos es mejor)'};
    for p = 1:2
        ax = subplot(1, 2, p);  hold(ax, 'on');
        lo = [E_.([nombresM{p} '_p05'])];  hi = [E_.([nombresM{p} '_p95'])];
        ok = ~isnan(lo);
        fill(ax, [x(ok) fliplr(x(ok))], [lo(ok) fliplr(hi(ok))], [0.75 0.75 0.75], ...
            'EdgeColor', 'none', 'FaceAlpha', 0.5);
        h1 = plot(ax, x, [E_.(nombresM{p})], '-', 'Color', [0.45 0.45 0.45], 'LineWidth', 1.5);
        h2 = plot(ax, x, [H_.(nombresM{p})], '-o', 'Color', [0.84 0.10 0.11], 'LineWidth', 1.5, ...
            'MarkerFaceColor', [0.84 0.10 0.11], 'MarkerSize', 4);
        h3 = plot(ax, 0, curvas(1).(nombresM{p}), 'ks', 'MarkerFaceColor', 'k', 'MarkerSize', 7);
        if kTau > 0
            yl = ylim(ax);
            plot(ax, 100 * kTau / n * [1 1], yl, ':', 'Color', [0.2 0.2 0.2]);
            text(ax, 100 * kTau / n, yl(2), sprintf(' \\tau = %.2f', P.TAU), 'VerticalAlignment', 'top');
        end
        xlabel(ax, '% de chips encuestados');  title(ax, titulos{p});  box(ax, 'off');
        if p == 1
            legend([h3 h2 h1], {'Solo SWGTR', 'Híbrido (por incertidumbre)', ...
                'Solo ECV (al azar, media y 5-95 %)'}, 'Location', 'southeast');
            legend('boxoff');
        end
    end
    print(fg, fullfile(dirSal, [P.CIUDAD '_curvas.png']), '-dpng', '-r150');
end

%% 8. Guardar
save(fullfile(dirSal, [P.CIUDAD '_escenarios.mat']), 'P', 'pliegue', 'entrena', 'incChip', ...
    'Ysw', 'curvas', 'resumen', 'lista', 'G', 'H', 'W', '-v7');
fprintf('\nResultados en %s\n', dirSal);

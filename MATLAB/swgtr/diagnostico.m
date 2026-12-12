%% diagnostico.m - Distribución de los niveles de IPM por ciudad (justifica el balanceo)
% Reproduce EXACTAMENTE la selección de chips y la partición de procesar_ciudad.m a partir de
% resultados/modelo_<ciudad>.mat, y reporta para cada ciudad:
%   1. Píxeles por nivel en la escena, en los chips usados, en entrenamiento y en prueba
%   2. Cuántos niveles distintos tiene cada chip de entrenamiento (lo que ve cada GTR local)
%   3. En cuántos chips de entrenamiento aparece cada nivel
%   4. Píxeles por nivel que recibe el GTR global: muestreo original (por chip) vs. balanceado
%   5. Distancia de cada chip de prueba al chip de entrenamiento más cercano (fuga espacial)
% Salidas en resultados/diagnostico/:
%   <ciudad>_niveles.csv      tabla del punto 1
%   <ciudad>_diagnostico.png  figura con los puntos 1, 2, 4 y 5
%   resumen.csv               una fila por ciudad con los indicadores clave
%
% Va en la misma carpeta que correr_ciudades.m (swgtr). Correr DESPUÉS de correr_ciudades.m.
clear; clc; close all;

aqui = fileparts(mfilename('fullpath'));                 % carpeta swgtr
base = fileparts(aqui);                                  % carpeta MATLAB
addpath(aqui);
dirDatos = fullfile(base, 'datos');
dirRes   = fullfile(base, 'resultados');
dirDiag  = fullfile(dirRes, 'diagnostico');
if ~exist(dirDiag, 'dir'), mkdir(dirDiag); end

CIUDADES = {};      % {} = todas las que tengan resultados/modelo_<ciudad>.mat, o p. ej. {'bogota'}
if isempty(CIUDADES)
    a = dir(fullfile(dirRes, 'modelo_*.mat'));
    CIUDADES = erase(erase({a.name}, 'modelo_'), '.mat');
end
if isempty(CIUDADES)
    error('No hay modelo_<ciudad>.mat en %s: corre primero correr_ciudades.m', dirRes);
end

NIV    = {'N1', 'N2', 'N3', 'N4', 'N5'};
PALETA = [0.10 0.59 0.25; 0.65 0.85 0.42; 0.95 0.85 0.35; 0.99 0.68 0.38; 0.84 0.10 0.11];  % = ver_mapa
resumen = [];

for c = 1:numel(CIUDADES)
    ciudad = CIUDADES{c};
    fprintf('\n==================== %s ====================\n', upper(ciudad));
    S = load(fullfile(dirRes, ['modelo_' ciudad '.mat']));
    P = S.P;
    archivo = fullfile(dirDatos, [ciudad '_s2_2018_2019.tif']);
    todos = cargar_chips(archivo, P);

    %% Misma selección y partición que procesar_ciudad.m
    rng(P.SEMILLA);
    chips = todos;
    if numel(chips) > P.MAX_CHIPS
        chips = chips(sort(randperm(numel(chips), P.MAX_CHIPS)));
    end
    n = numel(chips);
    if numel(S.perm) ~= n
        error(['modelo_%s.mat tiene %d chips y aquí salen %d: los parámetros o el GeoTIFF ' ...
               'cambiaron desde la corrida. Vuelve a correr correr_ciudades.m.'], ciudad, numel(S.perm), n);
    end
    nTr = S.nTrain;  nVa = S.nVal;
    train = chips(S.perm(1:nTr));
    test  = chips(S.perm(nTr+nVa+1:end));  nTe = numel(test);
    if isequal(vertcat(train.centroid), S.centroides)
        fprintf('Partición verificada: los %d chips de entrenamiento coinciden con los del modelo.\n', nTr);
    else
        warning('Los chips de entrenamiento NO coinciden con los guardados en el modelo.');
    end
    fprintf('Chip de %d px (%d m) | válidos en la escena %d | usados %d | entrenamiento %d | prueba %d\n', ...
        P.CH, P.CH*10, numel(todos), n, nTr, nTe);

    %% 1. Píxeles por nivel
    nombresG = {'Escena (chips válidos)'; 'Chips usados'; 'Entrenamiento'; 'Prueba'};
    Tn = [contar(todos); contar(chips); contar(train); contar(test)];
    pct = 100 * Tn ./ sum(Tn, 2);
    T1 = array2table([Tn, sum(Tn, 2)], 'RowNames', nombresG, 'VariableNames', [NIV, {'Total'}]);
    fprintf('\n1) Píxeles por nivel\n');  disp(T1);
    fprintf('   Porcentaje por nivel\n');
    disp(array2table(round(pct, 1), 'RowNames', nombresG, 'VariableNames', strcat(NIV, '_pct')));
    writetable(T1, fullfile(dirDiag, [ciudad '_niveles.csv']), 'WriteRowNames', true);

    nTrNiv = Tn(3, :);
    presentes = nTrNiv > 0;
    razon = max(nTrNiv) / min(nTrNiv(presentes));
    fprintf('   Razón de desbalance en entrenamiento (nivel más frecuente / menos frecuente): %.0f a 1\n', razon);
    if any(~presentes)
        fprintf('   ATENCIÓN: niveles ausentes en entrenamiento: %s\n', strjoin(NIV(~presentes), ', '));
    end

    %% 2. Niveles distintos por chip de entrenamiento
    porChip = cell2mat(arrayfun(@(ch) contar(ch), train(:), 'UniformOutput', false));   % nTr x 5
    nNiv = sum(porChip > 0, 2);
    distNiv = accumarray(nNiv, 1, [5 1])';
    fprintf('\n2) Niveles distintos por chip de entrenamiento (lo que ve cada GTR local del SWGTR)\n');
    disp(array2table([distNiv; round(100 * distNiv / nTr, 1)], 'RowNames', {'chips', '%'}, ...
        'VariableNames', {'un_nivel', 'dos', 'tres', 'cuatro', 'cinco'}));

    %% 3. En cuántos chips de entrenamiento aparece cada nivel
    chipsCon = sum(porChip > 0, 1);
    fprintf('3) Chips de entrenamiento que contienen cada nivel\n');
    disp(array2table([chipsCon; round(100 * chipsCon / nTr, 1)], 'RowNames', {'chips', '%'}, ...
        'VariableNames', NIV));

    %% 4. Píxeles que recibe el GTR global con cada esquema de muestreo
    porChipMax = ceil(P.N_GLOBAL / nTr);
    original   = sum(min(porChip, porChipMax), 1);           % hasta porChipMax de cada nivel en cada chip
    balanceado = min(sum(porChip, 1), P.N_GLOBAL);           % hasta N_GLOBAL de cada nivel en total
    nombresM = {sprintf('Original (%d por nivel y chip)', porChipMax); ...
                sprintf('Balanceado (%d por nivel)', P.N_GLOBAL)};
    fprintf('4) Píxeles por nivel con los que se entrena el GTR global\n');
    disp(array2table([original; balanceado], 'RowNames', nombresM, 'VariableNames', NIV));
    fprintf('   Proporción del nivel 1 en el entrenamiento: original %.0f %% | balanceado %.0f %%\n', ...
        100 * original(1) / sum(original), 100 * balanceado(1) / sum(balanceado));

    %% 5. Cercanía entre prueba y entrenamiento (fuga espacial)
    cTr = vertcat(train.centroid);  cTe = vertcat(test.centroid);
    D = sqrt((cTe(:, 1) - cTr(:, 1)').^2 + (cTe(:, 2) - cTr(:, 2)').^2);
    Ds = sort(D, 2);
    dmin = Ds(:, 1);
    dU   = Ds(:, min(P.U, nTr));                              % distancia al último vecino que vota
    lado = P.CH * 10;
    pegados = 100 * mean(dmin <= lado * sqrt(2) + 1);
    fprintf('\n5) Cercanía de los chips de prueba a los de entrenamiento\n');
    fprintf('   Con un chip de entrenamiento tocándolo: %.0f %%\n', pegados);
    fprintf('   Distancia mediana al vecino más cercano: %.0f m (lado del chip: %d m)\n', median(dmin), lado);
    fprintf('   Distancia mediana al vecino número %d (último que vota): %.0f m\n', min(P.U, nTr), median(dU));

    %% Conclusiones automáticas
    pctUno = 100 * distNiv(1) / nTr;
    fprintf('\nCONCLUSIONES (%s)\n', ciudad);
    if razon > 10
        fprintf('  - Desbalance fuerte (%.0f a 1): se justifica balancear el muestreo.\n', razon);
    else
        fprintf('  - Desbalance moderado (%.0f a 1).\n', razon);
    end
    if pctUno > 50
        fprintf('  - %.0f %% de los GTR locales ven un solo nivel: conviene aumentar P.CH.\n', pctUno);
    end
    if pegados > 50
        fprintf('  - %.0f %% de los chips de prueba tienen un vecino pegado: probable fuga espacial,\n', pegados);
        fprintf('    conviene la partición por bloques.\n');
    end
    fprintf('  - OA y MAE de referencia: la mayoritaria acierta %.0f %% de los píxeles de prueba.\n', ...
        max(pct(4, :)));

    %% Figura
    f = figure('Name', ciudad, 'Color', 'w', 'Position', [100 100 1100 750]);
    ax = subplot(2, 2, 1);
    b = bar(ax, pct(3:4, :)', 'grouped');
    b(1).FaceColor = [0.35 0.35 0.35];  b(2).FaceColor = [0.70 0.70 0.70];
    set(ax, 'XTickLabel', NIV);  ylabel(ax, '% de píxeles');
    legend(ax, {'Entrenamiento', 'Prueba'}, 'Location', 'northeast');  legend(ax, 'boxoff');
    title(ax, 'Distribución de niveles');  box(ax, 'off');

    ax = subplot(2, 2, 2);
    bar(ax, 100 * distNiv / nTr, 'FaceColor', [0.35 0.35 0.35]);
    set(ax, 'XTickLabel', {'1', '2', '3', '4', '5'});
    xlabel(ax, 'niveles distintos en el chip');  ylabel(ax, '% de chips de entrenamiento');
    title(ax, 'Lo que ve cada GTR local');  box(ax, 'off');

    ax = subplot(2, 2, 3);
    b = bar(ax, [original; balanceado]', 'grouped');
    b(1).FaceColor = [0.35 0.35 0.35];  b(2).FaceColor = [0.70 0.70 0.70];
    set(ax, 'XTickLabel', NIV);  ylabel(ax, 'píxeles');
    legend(ax, {'Original', 'Balanceado'}, 'Location', 'northeast');  legend(ax, 'boxoff');
    title(ax, 'Entrenamiento del GTR global');  box(ax, 'off');

    ax = subplot(2, 2, 4);
    histogram(ax, dmin, 'FaceColor', [0.35 0.35 0.35], 'EdgeColor', 'w');
    xline(ax, lado * sqrt(2), '--', 'chip tocándolo', 'LabelVerticalAlignment', 'top');
    xlabel(ax, 'distancia al chip de entrenamiento más cercano (m)');  ylabel(ax, 'chips de prueba');
    title(ax, 'Cercanía prueba–entrenamiento');  box(ax, 'off');

    sgtitle(f, sprintf('%s: chips de %d m, %d de entrenamiento y %d de prueba', ...
        ciudad, lado, nTr, nTe), 'Interpreter', 'none');
    print(f, fullfile(dirDiag, [ciudad '_diagnostico.png']), '-dpng', '-r150');

    %% Fila del resumen
    fila = struct('ciudad', ciudad, 'CH_m', lado, 'chipsValidos', numel(todos), 'chipsUsados', n, ...
        'nTrain', nTr, 'nTest', nTe, ...
        'pctN1', pct(3, 1), 'pctN2', pct(3, 2), 'pctN3', pct(3, 3), 'pctN4', pct(3, 4), 'pctN5', pct(3, 5), ...
        'razonDesbalance', razon, 'pctChipsUnNivel', pctUno, ...
        'pctPruebaPegados', pegados, 'dminMediana_m', median(dmin));
    resumen = [resumen; fila]; %#ok<AGROW>
end

%% Resumen de todas las ciudades
R = struct2table(resumen);
fprintf('\n==================== RESUMEN ====================\n');
disp(R);
writetable(R, fullfile(dirDiag, 'resumen.csv'));
fprintf('Resultados en %s\n', dirDiag);

%% ------------------------------------------------------------------------------------------
function c = contar(cs)
% Píxeles de cada nivel 1..5 en un conjunto de chips (0 = sin dato, se ignora).
if isempty(cs), c = zeros(1, 5); return; end
m = [cs.mask];  m = m(m > 0);
c = accumarray(m(:), 1, [5 1])';
end

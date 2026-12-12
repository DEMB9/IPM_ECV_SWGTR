function [filas, modelo] = procesar_ciudad(ciudad, archivo, P, dirSal)
% PROCESAR_CIUDAD  Experimento completo de una ciudad (lo llama correr_ciudades.m).
%   filas  : métricas en los chips de prueba, una fila por método
%   modelo : modelos ajustados, partición y chips de prueba (queda en modelo_<ciudad>.mat)
% El modelo y la figura se guardan ANTES del mapa completo: si el mapa falla, no se pierden.
if ~isfile(archivo), error('no existe %s', archivo); end

%% 1. Chips y partición 72.8 / 16.8 / 10.4 (la validación no se usa, como en el paper)
[chips, H, W] = cargar_chips(archivo, P);
rng(P.SEMILLA);
if numel(chips) > P.MAX_CHIPS, chips = chips(sort(randperm(numel(chips), P.MAX_CHIPS))); end
n = numel(chips);
if n < P.MIN_CHIPS
    error(['solo %d chips válidos (mínimo %d). Con P.EXIGIR_5 = true en ciudades pequeñas o ' ...
        'poco desiguales hay pocos chips con los 5 niveles: baja P.CH o usa P.EXIGIR_5 = false'], ...
        n, P.MIN_CHIPS);
end
perm = randperm(n);
nTr = floor(0.728 * n);  nVa = floor(0.168 * n);
grupo = zeros(1, n);                                   % 1 = entrenamiento, 2 = validación, 3 = prueba
grupo(perm) = [ones(1, nTr), 2*ones(1, nVa), 3*ones(1, n - nTr - nVa)];
train = chips(perm(1:nTr));  test = chips(perm(nTr+nVa+1:end));  nTe = numel(test);
fprintf('Chips: %d | entrenamiento %d | validación %d | prueba %d\n', n, nTr, nVa, nTe);

%% 2. Ajuste
rng(0);   % muestreo de píxeles: mismo estado que el swgtr_fit anterior (reproduce sus métricas)
tic;
M = cell(nTr, 1);                                      % SWGTR: un GTR por chip de entrenamiento
for j = 1:nTr
    M{j} = gtr_entrenar(train(j), P.N_CLASE, P);
    if mod(j, 50) == 0, fprintf('  %d/%d modelos\n', j, nTr); end
end
tSW = toc;
tic;  Mg = gtr_entrenar(train, ceil(P.N_GLOBAL / nTr), P);  tGl = toc;   % un solo GTR, sin espacio
etiq = [train.mask];  mayor = mode(etiq(etiq > 0));                      % nivel más frecuente
fprintf('Ajuste: SWGTR %.0f s, GTR global %.0f s\n', tSW, tGl);

%% 3. Predicción de los chips de prueba con los cuatro métodos
metodos = {'SWGTR', 'IDW', 'GTR_global', 'Mayoritaria'};
Y = zeros(P.CH^2, nTe);  Yp = zeros(P.CH^2, nTe, 4);
for t = 1:nTe
    Y(:, t)     = test(t).mask(:);
    Yp(:, t, 1) = reshape(voto_vecinos(test(t), train, M, P), [], 1);
    Yp(:, t, 2) = reshape(voto_vecinos(test(t), train, {}, P), [], 1);    % votan las máscaras
    Yp(:, t, 3) = gtr_clases({Mg}, test(t), P.WIN);
    Yp(:, t, 4) = mayor;
end

%% 4. Métricas agregadas sobre todos los píxeles de prueba (las _chip promedian por chip)
filas = [];
tAjuste = [tSW 0 tGl 0];
for k = 1:4
    g = metricas(Y, Yp(:, :, k));
    R = nan(nTe, 5);
    for t = 1:nTe
        m = metricas(Y(:, t), Yp(:, t, k));
        R(t, :) = [m.OA m.AA m.KI m.ABC m.MAE];
    end
    Rm = mean(R, 1, 'omitnan');
    filas = [filas; struct('ciudad', ciudad, 'metodo', metodos{k}, 'H', H, 'W', W, ...
        'nChips', n, 'nTrain', nTr, 'nTest', nTe, 'nPixTest', nnz(Y), ...
        'OA', g.OA, 'AA', g.AA, 'KI', g.KI, 'ABC', g.ABC, 'MAE', g.MAE, ...
        'OA_chip', Rm(1), 'AA_chip', Rm(2), 'KI_chip', Rm(3), 'ABC_chip', Rm(4), ...
        'MAE_chip', Rm(5), 'tAjuste', tAjuste(k))]; %#ok<AGROW>
    fprintf('%-12s OA %.3f  AA %.3f  KI %.3f  MAE %.3f\n', metodos{k}, g.OA, g.AA, g.KI, g.MAE);
end

%% 5. Figura de un chip de prueba
ch = test(end);
[pred, unc] = voto_vecinos(ch, train, M, P);
f = figure('Visible', 'off');
subplot(1,4,1); image(ch.image(:, :, [3 2 1])); axis image off; title([ciudad ' - RGB'], 'Interpreter', 'none');
subplot(1,4,2); imagesc(ch.mask, [0 5]);       axis image off; title('Verdad');
subplot(1,4,3); imagesc(pred, [0 5]);          axis image off; title('SWGTR');
subplot(1,4,4); imagesc(unc);                  axis image off; title('Incertidumbre'); colorbar;
print(f, fullfile(dirSal, ['chip_' ciudad '.png']), '-dpng', '-r150');
close(f);

%% 6. Guardar el modelo (antes del mapa, que es lo más largo)
modelo = struct('ciudad', ciudad, 'P', P, 'config', P.CONFIG, 'perm', perm, 'nTrain', nTr, ...
                'nVal', nVa, 'M', {M}, 'Mg', {Mg}, 'centroides', vertcat(train.centroid), 'test', test);
save(fullfile(dirSal, ['modelo_' ciudad '.mat']), '-struct', 'modelo');
fprintf('Modelo guardado: modelo_%s.mat\n', ciudad);

%% 7. Mapa de toda la ciudad: a cada chip lo votan sus vecinos de entrenamiento (nunca él mismo)
if P.MAPA
    fprintf('Mapa completo (%d chips)...\n', n);
    capa.pred   = zeros(H, W, 'uint8');   capa.verdad    = zeros(H, W, 'uint8');
    capa.incert = nan(H, W, 'single');    capa.particion = zeros(H, W, 'uint8');
    for k = 1:n
        ch = chips(k);
        [pred, unc] = voto_vecinos(ch, train, M, P);
        pred(ch.mask == 0) = 0;  unc(ch.mask == 0) = NaN;
        r = (ch.fila-1)*P.CH + (1:P.CH);  c = (ch.col-1)*P.CH + (1:P.CH);
        capa.pred(r, c)   = pred;  capa.verdad(r, c)    = ch.mask;
        capa.incert(r, c) = unc;   capa.particion(r, c) = grupo(k);
        if mod(k, 100) == 0, fprintf('  %d/%d chips\n', k, n); end
    end
    exportar_mapas(capa, archivo, fullfile(dirSal, 'mapas', ciudad));
end

end

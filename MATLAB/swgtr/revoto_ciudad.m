function T = revoto_ciudad(P, dirSal)
% REVOTO_CIUDAD  Escenarios en los que los chips encuestados SE SUMAN al SWGTR.
% En escenarios_ciudad.m, el híbrido deja en los chips no encuestados la predicción hecha solo con
% los chips del censo de entrenamiento (a 1.6 km en la mediana), y la ECV rellena por IDW usando
% también lo encuestado. Aquí, como en el SWGTR original, todo chip con nivel conocido (censo de
% entrenamiento + encuestados) aporta su GTR al voto de sus vecinos, así que la predicción de un
% chip no encuestado aprovecha los encuestados cercanos.
% Diseños de la muestra (las mismas k encuestas en todos):
%   Hibrido_SW : los k más inciertos;                         resto por SWGTR (censo + encuestados)
%   Mixto_SW   : k/2 más inciertos + k/2 al azar del resto;   resto por SWGTR
%   Azar_SW    : k al azar;                                   resto por SWGTR
%   Azar_IDW   : k al azar;                                   resto por IDW  (= Solo ECV)
% Usa la incertidumbre y la partición guardadas en <ciudad>_escenarios.mat (misma semilla).
% Opcionales: P.FRACS_SW = fracciones donde se corre el revoto con SWGTR (las demás de
% P.FRACS_RV solo corren el IDW, que es barato); P.SOLO_AZAR = true omite Hibrido_SW y Mixto_SW.
% Salida: <ciudad>_revoto.csv en dirSal.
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


E = load(fullfile(dirSal, [P.CIUDAD '_escenarios.mat']), 'pliegue', 'incChip');
if numel(E.pliegue) ~= n || any(double(E.pliegue(:)) ~= pliegue)
    error('la partición no coincide con %s_escenarios.mat', P.CIUDAD);
end
incChip = E.incChip(:)';

%% 3. Máscaras y vecindario
nPix = P.CH^2;
Y = zeros(nPix, n);
for j = 1:n, Y(:, j) = chips(j).mask(:); end
Yoh = zeros(nPix * 5, n, 'single');
for j = 1:n, Yoh(:, j) = reshape(single(Y(:, j) == 1:5), [], 1); end
mayorK = zeros(1, P.K);
for k = 1:P.K, e = Y(:, entrena(:, k));  mayorK(k) = mode(e(e > 0)); end
[~, ordenInc] = sort(incChip, 'descend');

%% 4. Escenarios con revoto
T = struct('escenario', {}, 'frac', {}, 'k_chips', {}, 'rep', {}, 'OA', {}, 'AA', {}, 'KI', {}, 'MAE', {});
for a = 1:numel(P.FRACS_RV)
    k = round(P.FRACS_RV(a) * n);
    for r = 1:P.REPS_RV
        rng(P.SEMILLA * 1000 + r);  perm = randperm(n);
        disenos = {};
        conSW = ~isfield(P, 'FRACS_SW') || any(abs(P.FRACS_SW - P.FRACS_RV(a)) < 1e-9);
        todos = ~isfield(P, 'SOLO_AZAR') || ~P.SOLO_AZAR;
        if todos && conSW
            if r == 1
                enc = false(n, 1);  enc(ordenInc(1:k)) = true;  disenos(end+1, :) = {'Hibrido_SW', enc, 'sw'};
            end
            enc = false(n, 1);  enc(ordenInc(1:floor(k/2))) = true;
            resto = perm(~enc(perm));  enc(resto(1:k - floor(k/2))) = true;
            disenos(end+1, :) = {'Mixto_SW', enc, 'sw'};
        end
        enc = false(n, 1);  enc(perm(1:k)) = true;
        if conSW, disenos(end+1, :) = {'Azar_SW', enc, 'sw'}; end
        disenos(end+1, :) = {'Azar_IDW', enc, 'idw'};
        for d = 1:size(disenos, 1)
            enc = disenos{d, 2};  Yp = Y;
            for i = find(~enc)'
                V = entrena(:, pliegue(i)) | enc;  V(i) = false;
                if strcmp(disenos{d, 3}, 'sw')
                    v = find(V);
                    pred = voto_vecinos_suave(chips(i), cen(v, :), M(v), P);
                    Yp(:, i) = pred(:);
                else
                    Yp(:, i) = idw_chips(i, V, D, Yoh, P, mayorK(pliegue(i)));
                end
            end
            m = metricas(Y, Yp);
            T(end+1) = struct('escenario', disenos{d, 1}, 'frac', P.FRACS_RV(a), 'k_chips', k, ...
                'rep', r, 'OA', m.OA, 'AA', m.AA, 'KI', m.KI, 'MAE', m.MAE); %#ok<AGROW>
            fprintf('  %3.0f%%  rep %d  %-11s KI %.3f  MAE %.3f\n', 100 * P.FRACS_RV(a), r, ...
                disenos{d, 1}, m.KI, m.MAE);
        end
    end
    writetable(struct2table(T), fullfile(dirSal, [P.CIUDAD '_revoto.csv']));
end
fprintf('Revoto de %s listo: %s\n', P.CIUDAD, fullfile(dirSal, [P.CIUDAD '_revoto.csv']));
end

%% comparar_incertidumbre.m - ¿Qué medida de incertidumbre del SWGTR señala mejor sus errores?
% Usa los modelo_<ciudad>.mat ya guardados (no reentrena). Para cada chip de prueba calcula el
% voto del SWGTR y varias medidas de incertidumbre (voto_vecinos_suave.m), y las compara con:
%   AUROC          qué tan bien separa píxeles mal clasificados de bien clasificados (0.5 = azar)
%   rho_pixel      correlación de Spearman con el error absoluto en niveles |pred - verdad|
%   rho_chip       Spearman entre la incertidumbre media del chip y su error medio
%   ganancia_10/25 escenario híbrido simplificado: kappa al "encuestar" (reemplazar por la verdad)
%                  el 10 % / 25 % de los chips más inciertos, menos el kappa al encuestar al azar
% Salidas (en la carpeta de los modelos):
%   incertidumbre_por_ciudad.csv, incertidumbre_resumen.csv, incertidumbre_auroc.png
% Solo MATLAB base (sin Statistics Toolbox).
clear; clc;
aqui = fileparts(mfilename('fullpath'));  base = fileparts(aqui);
addpath(aqui);

CARPETA = fullfile(base, 'resultados', 'todos_los_chips');   % o fullfile(base, 'resultados')
REPS_AZAR = 30;  rng(0);

a = dir(fullfile(CARPETA, 'modelo_*.mat'));
if isempty(a), error('No hay modelo_*.mat en %s', CARPETA); end
nombresMed = {'paper', 'uno_n', 'entropia', 'margen', 'suave', 'suave_entropia', 'dist_min'};
etiquetas  = {'sqrt(n(1-n)) (paper)', '1 - n', 'Entropía de votos', 'Margen', ...
              'Suave: 1 - max(prob)', 'Suave: entropía', 'Distancia al vecino'};
filas = [];
for k = 1:numel(a)
    S = load(fullfile(CARPETA, a(k).name));
    fprintf('%s: %d chips de prueba\n', S.ciudad, numel(S.test));
    Y = {};  Pr = {};  U = struct();  for m = nombresMed, U.(m{1}) = {}; end
    for t = 1:numel(S.test)
        ch = S.test(t);  ok = ch.mask > 0;
        if ~any(ok(:)), continue; end
        [pred, inc] = voto_vecinos_suave(ch, S.centroides, S.M, S.P);
        Y{end+1} = ch.mask(ok);  Pr{end+1} = pred(ok); %#ok<SAGROW>
        for m = nombresMed, U.(m{1}){end+1} = inc.(m{1})(ok); end
    end
    y = vertcat(Y{:});  p = vertcat(Pr{:});  err = double(y ~= p);  aerr = abs(y - p);
    nch = numel(Y);
    for m = 1:numel(nombresMed)
        u = vertcat(U.(nombresMed{m}){:});
        uc = cellfun(@mean, U.(nombresMed{m}));
        ec = cellfun(@(yy, pp) mean(abs(yy - pp)), Y, Pr);
        g = zeros(1, 2);  f = [0.10 0.25];
        for j = 1:2
            kk = max(1, round(f(j) * nch));
            [~, o] = sort(uc, 'descend');
            kh = kappa_sel(Y, Pr, o(1:kk));
            kr = mean(arrayfun(@(~) kappa_sel(Y, Pr, randperm(nch, kk)), 1:REPS_AZAR));
            g(j) = kh - kr;
        end
        filas = [filas; struct('ciudad', S.ciudad, 'medida', etiquetas{m}, ...
            'AUROC', auroc(u, err), 'rho_pixel', spearman(u, aerr), ...
            'rho_chip', spearman(uc(:), ec(:)), 'ganancia_10', g(1), 'ganancia_25', g(2))]; %#ok<AGROW>
    end
end
T = struct2table(filas);
writetable(T, fullfile(CARPETA, 'incertidumbre_por_ciudad.csv'));
R = groupsummary(T, 'medida', 'mean', {'AUROC', 'rho_pixel', 'rho_chip', 'ganancia_10', 'ganancia_25'});
R = sortrows(R, 'mean_AUROC', 'descend');
disp(R);
writetable(R, fullfile(CARPETA, 'incertidumbre_resumen.csv'));

f = figure('Visible', 'off');
barh(R.mean_AUROC);  set(gca, 'YTick', 1:height(R), 'YTickLabel', R.medida, 'YDir', 'reverse');
xline(0.5, '--');  xlabel('AUROC para detectar píxeles mal clasificados');  xlim([0.4 1]);
title('Medidas de incertidumbre del SWGTR');
print(f, fullfile(CARPETA, 'incertidumbre_auroc.png'), '-dpng', '-r150');  close(f);

%% ---------- Funciones locales ----------
function a = auroc(u, e)
% Área bajo la curva ROC por la fórmula de Mann-Whitney, con rangos promedio en empates.
r = rangos(u);  n1 = sum(e == 1);  n0 = sum(e == 0);
if n1 == 0 || n0 == 0, a = NaN; return; end
a = (sum(r(e == 1)) - n1 * (n1 + 1) / 2) / (n1 * n0);
end

function rho = spearman(x, y)
rx = rangos(x);  ry = rangos(y);
C = corrcoef(rx, ry);  rho = C(1, 2);
end

function r = rangos(x)
% Rangos con promedio en los empates (como tiedrank, sin Statistics Toolbox).
x = x(:);  [xs, o] = sort(x);  n = numel(x);  r = zeros(n, 1);
i = 1;
while i <= n
    j = i;
    while j < n && xs(j + 1) == xs(i), j = j + 1; end
    r(o(i:j)) = (i + j) / 2;  i = j + 1;
end
end

function k = kappa_sel(Y, Pr, sel)
% Kappa al reemplazar por la verdad los chips en sel.
Pq = Pr;  Pq(sel) = Y(sel);
m = metricas(vertcat(Y{:}), vertcat(Pq{:}));  k = m.KI;
end

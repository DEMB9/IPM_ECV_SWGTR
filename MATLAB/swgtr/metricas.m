function m = metricas(y, p)
% METRICAS  Métricas ordinales del paper (Sección 5.3) sobre los píxeles con nivel observado.
%   y, p : niveles observados y predichos, de cualquier forma (y = 0 = sin dato, se ignora)
%   OA  exactitud global          AA  exactitud promedio por nivel     KI  kappa
%   CS  curva de puntuación acumulada (aciertos a distancia <= 0..4 niveles)
%   ABC área bajo CS, en [0, 1]    MAE error absoluto medio, en niveles
C = 5;
y = y(:);  p = p(:);  ok = y > 0;
A = accumarray([y(ok) p(ok)], 1, [C C]);       % confusión: filas = real, columnas = predicho
N = sum(A(:));
D = abs((1:C)' - (1:C));                       % distancia entre niveles
m.OA  = trace(A) / N;
pe    = (sum(A, 1) * sum(A, 2)) / N^2;
m.KI  = (m.OA - pe) / (1 - pe);
rec   = diag(A) ./ sum(A, 2);                  % recall por nivel (NaN si el nivel no aparece)
m.AA  = mean(rec(~isnan(rec)));
m.CS  = arrayfun(@(k) sum(A(D <= k)) / N, 0:C-1);
m.ABC = trapz(0:C-1, m.CS) / (C - 1);
m.MAE = sum(A(:) .* D(:)) / N;
m.recall = rec';
m.confusion = A;
end

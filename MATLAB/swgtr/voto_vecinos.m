function [pred, unc, nGana, sinVoto] = voto_vecinos(chip, train, M, P)
% VOTO_VECINOS  Voto espacial del SWGTR (Ec. 12 del paper): los P.U chips de entrenamiento más
% cercanos votan por el nivel de cada píxel, con pesos 1/d^P.ALPHA normalizados.
%   M = un GTR por chip de entrenamiento -> cada vecino vota con lo que predice su GTR (SWGTR)
%   M = {}                               -> cada vecino vota con su máscara observada (IDW, sin imagen)
%   pred    : nivel 1..5 de cada píxel;  unc : incertidumbre sqrt(n(1-n)) del nivel ganador
%   nGana   : fracción ponderada de votos del nivel ganador, en [0, 1]
%   sinVoto : true donde ningún vecino votó (solo pasa con M = {}; ahí pred queda en 1 por defecto)
d = sqrt(sum((vertcat(train.centroid) - chip.centroid).^2, 2));
d(d < 1e-6) = Inf;                             % un chip de entrenamiento no vota por sí mismo
[d, orden] = sort(d);
u = min(P.U, sum(isfinite(d)));
vec = orden(1:u);
w = 1 ./ d(1:u).^P.ALPHA;  w = w / sum(w);
if isempty(M)
    K = reshape([train(vec).mask], [], u);     % nivel observado de cada vecino (0 = no vota)
else
    K = gtr_clases(M(vec), chip, P.WIN);       % nivel que predice el GTR de cada vecino
end
votos = zeros(size(K, 1), 5);
for q = 1:u
    votos = votos + w(q) * (K(:, q) == 1:5);
end
[nGana, pred] = max(votos, [], 2);
sinVoto = reshape(nGana <= 0, size(chip.mask));
nGana = min(max(nGana, 0), 1);                 % evita valores complejos por redondeo
pred = reshape(pred, size(chip.mask));
unc  = reshape(sqrt(nGana .* (1 - nGana)), size(chip.mask));
nGana = reshape(nGana, size(chip.mask));
end

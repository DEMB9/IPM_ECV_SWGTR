function [pred, inc, prob] = voto_vecinos_suave(chip, centroides, M, P)
% VOTO_VECINOS_SUAVE  Voto espacial del SWGTR con varias medidas de incertidumbre.
% Da el mismo nivel predicho que voto_vecinos.m, pero además usa los PUNTAJES de cada GTR
% (no solo el nivel ganador) para construir una distribución "suave" de probabilidad.
%   chip       : struct con .image (CH x CH x B), .mask y .centroid
%   centroides : nTrain x 2, centroides de los chips de entrenamiento (modelo.centroides)
%   M          : cell con un GTR por chip de entrenamiento (modelo.M)
%   P          : parámetros (usa P.U, P.ALPHA, P.WIN)
% Salidas:
%   pred : nivel 1..5 por píxel (idéntico a voto_vecinos)
%   inc  : struct de mapas CH x CH, mayor = más incierto:
%          .paper     sqrt(n(1-n)), n = fracción ponderada de votos del nivel ganador
%          .uno_n     1 - n
%          .entropia  entropía normalizada de los votos
%          .margen    1 - (n1 - n2), diferencia entre los dos niveles más votados
%          .suave     1 - max(prob)   <- la mejor en comparar_incertidumbre.m
%          .suave_entropia  entropía normalizada de prob
%          .dist_min  distancia (m) al chip de entrenamiento más cercano (constante en el chip)
%   prob : CH x CH x 5, promedio ponderado por 1/d^alpha de los puntajes de cada GTR,
%          recortados en 0 y normalizados para que sumen 1.
% No requiere tensor_toolbox: el GTR de rango uno se evalúa directamente.
c = chip.centroid(:)';
d = sqrt(sum((centroides - c).^2, 2));
d(d < 1e-6) = Inf;
[d, orden] = sort(d);
u = min(P.U, sum(isfinite(d)));
vec = orden(1:u);
w = 1 ./ d(1:u).^P.ALPHA;  w = w / sum(w);

[H, W, ~] = size(chip.image);
[r, cc] = ind2sub([H W], (1:H*W)');
X = extract_patches(chip.image, r, cc, P.WIN);            % B x win1 x win2 x N
[B, w1, w2, N] = size(X);
Xr = reshape(X, B, w1*w2, N);

votos = zeros(N, 5);  prob = zeros(N, 5);
for q = 1:u
    S = puntajes_gtr(Xr, M{vec(q)}, w1, w2);               % 5 x N
    [~, k] = max(S, [], 1);
    votos = votos + w(q) * (k(:) == 1:5);
    Sp = max(S, 0)';  tot = sum(Sp, 2);                    % N x 5
    Sp(tot > 0, :) = Sp(tot > 0, :) ./ tot(tot > 0);
    Sp(tot <= 0, :) = 0.2;
    prob = prob + w(q) * Sp;
end
[n, pred] = max(votos, [], 2);
n = min(max(n, 0), 1);
vs = sort(votos, 2, 'descend');

inc.paper    = reshape(sqrt(n .* (1 - n)), H, W);
inc.uno_n    = reshape(1 - n, H, W);
inc.entropia = reshape(entropia5(votos), H, W);
inc.margen   = reshape(1 - (vs(:, 1) - vs(:, 2)), H, W);
inc.suave    = reshape(1 - max(prob, [], 2), H, W);
inc.suave_entropia = reshape(entropia5(prob), H, W);
inc.dist_min = d(1) * ones(H, W);
pred = reshape(pred, H, W);
prob = reshape(prob, H, W, 5);
end

function S = puntajes_gtr(Xr, m, w1, w2)
% trr_test de rango uno: S(c,n) = sum_b M1(c,b) sum_{i,j} M2(i) M3(j) X(b,i,j,n)
K = reshape(m{2}(:) * m{3}(:)', 1, w1*w2);                 % 1 x (w1*w2), mismo orden que reshape
xb = squeeze(sum(Xr .* K, 2));                             % B x N
if size(Xr, 1) == 1, xb = xb(:)'; end
S = m{1} * xb;                                             % 5 x N
end

function h = entropia5(Q)
Q = Q ./ max(sum(Q, 2), eps);
Q = min(max(Q, 1e-12), 1);
h = -sum(Q .* log(Q), 2) / log(5);
end

function p = idw_chips(i, V, D, Yoh, P, mayor)
% IDW_CHIPS  Nivel de cada píxel del chip i interpolado desde chips con nivel conocido
% (sin imagen): los P.U chips de V más cercanos votan con su máscara, con pesos 1/d^P.ALPHA.
% Es la misma regla que voto_vecinos(chip, conocidos, {}, P), pero con las máscaras ya en
% one-hot para que el escenario de muestreo, que la repite miles de veces, sea rápido.
%   i     : chip a predecir;  V : n x 1 lógico, chips con nivel conocido (i se excluye)
%   D     : n x n distancias entre centroides (m)
%   Yoh   : (píxeles*5) x n, máscara de cada chip en one-hot (single)
%   mayor : nivel que se asigna donde ningún vecino tiene dato (o si no hay vecinos)
nPix = size(Yoh, 1) / 5;
V(i) = false;
idx = find(V);
if isempty(idx), p = repmat(mayor, nPix, 1); return; end
[d, o] = sort(D(i, idx));
u = min(P.U, numel(idx));
vec = idx(o(1:u));
w = 1 ./ d(1:u)'.^P.ALPHA;  w = w / sum(w);
votos = reshape(Yoh(:, vec) * single(w), nPix, 5);
[nG, p] = max(votos, [], 2);
p(nG <= 0) = mayor;
p = double(p);
end

function [pliegue, bloque] = particion_bloques(chips, P)
% PARTICION_BLOQUES  Validación cruzada espacial: agrupa los chips en bloques de
% P.BLOQUE x P.BLOQUE chips de la grilla y reparte los bloques completos en P.K pliegues.
% Los bloques se recorren en orden aleatorio y cada uno va al pliegue que lleve menos chips,
% así los pliegues quedan de tamaño parecido aunque los bloques tengan distinto número de chips.
%   pliegue(i) : pliegue 1..P.K del chip i
%   bloque(i)  : bloque al que pertenece el chip i
% Llamar después de rng(...) para que sea reproducible.
f = [chips.fila];  c = [chips.col];
[~, ~, bloque] = unique([ceil(f(:) / P.BLOQUE), ceil(c(:) / P.BLOQUE)], 'rows');
bloque = bloque(:)';
nB = max(bloque);
if nB < P.K
    error('solo hay %d bloques para %d pliegues: reduce P.BLOQUE o P.K', nB, P.K);
end
tam = accumarray(bloque(:), 1)';
carga = zeros(1, P.K);
pB = zeros(1, nB);
for b = randperm(nB)
    [~, k] = min(carga);
    pB(b) = k;
    carga(k) = carga(k) + tam(b);
end
pliegue = pB(bloque);
end

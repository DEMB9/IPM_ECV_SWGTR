function M = gtr_entrenar(chips, nPorNivel, P)
% GTR_ENTRENAR  Ajusta un GTR (trr_train de Liu et al.) con píxeles de uno o varios chips.
% De cada chip toma al azar hasta nPorNivel píxeles de cada nivel 1..5 (muestreo
% estratificado); cada píxel entra con su ventana P.WIN de las 4 bandas.
%   SWGTR:      gtr_entrenar(train(j), P.N_CLASE, P)          un modelo por chip
%   GTR global: gtr_entrenar(train, ceil(P.N_GLOBAL/nTr), P)  un modelo con todos los chips
X = cell(numel(chips), 1);  y = cell(numel(chips), 1);
for k = 1:numel(chips)
    mk = chips(k).mask;  idx = [];
    for c = 1:5
        cand = find(mk == c);
        if isempty(cand), continue; end
        cand = cand(randperm(numel(cand)));
        idx = [idx; cand(1:min(nPorNivel, end))]; %#ok<AGROW>
    end
    [r, cc] = ind2sub(size(mk), idx);
    X{k} = extract_patches(chips(k).image, r, cc, P.WIN);    % 4 x 9 x 9 x N
    y{k} = mk(idx);
end
X = cat(4, X{:});  y = vertcat(y{:});
T = double((1:5)' == y');                                    % niveles en one-hot: 5 x N
M = trr_train(T, X, struct('lam', P.LAMBDA, 'neg', P.NEG, 'maxit', 200, 'tol', 1e-3, 'verb', 0));
end

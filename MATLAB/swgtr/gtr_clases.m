function K = gtr_clases(Ms, chip, win)
% GTR_CLASES  Nivel (1..5) que asigna cada GTR de la celda Ms a cada píxel del chip.
%   K : (píxeles del chip) x numel(Ms)
[H, W, ~] = size(chip.image);
[r, c] = ind2sub([H W], (1:H*W)');
X = extract_patches(chip.image, r, c, win);
K = zeros(H*W, numel(Ms));
for q = 1:numel(Ms)
    [~, k] = max(trr_test(X, Ms{q}), [], 1);
    K(:, q) = k;
end
end

function P = extract_patches(img, r, c, win)
% EXTRACT_PATCHES  Ventanas win(1) x win(2) centradas en los píxeles (r, c) de img (H x W x B).
%   P : B x win(1) x win(2) x N, el formato de trr_train / trr_test.
% Borde en espejo (como padarray 'symmetric' del demo de Liu), sin Image Processing Toolbox.
[H, W, B] = size(img);
h = floor(win(1)/2);  w = floor(win(2)/2);
pad = img([h:-1:1, 1:H, H:-1:H-h+1], [w:-1:1, 1:W, W:-1:W-w+1], :);
[Hp, Wp, ~] = size(pad);
N = numel(r);
P = zeros(B, win(1), win(2), N, 'like', img);
for a = 1:win(1)
    for b = 1:win(2)
        idx = sub2ind([Hp Wp], r(:) + a - 1, c(:) + b - 1) + (0:B-1) * Hp * Wp;   % N x B
        P(:, a, b, :) = reshape(pad(idx)', B, 1, 1, N);
    end
end
end
